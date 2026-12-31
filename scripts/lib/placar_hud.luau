-- placar_hud: baseball HUD. All layout numbers are 1920x1080 and scaled to the viewport.
-- Registers nothing. The host calls hud:update(dt) from its tick and hud:draw() from
-- vise.ui.on_hud.
--
--   local Placar = require("placar_hud")
--   local hud = Placar.new()            -- or Placar.new({ image_dir = "placar/" })
--   hud:set_state{ inning = 1, top = false, balls = 0, strikes = 0, outs = 0,
--                  runs_home = 0, runs_away = 0, line = { away = {0}, home = {} },
--                  hits_home = 0, hits_away = 0 }
--   hud:cards({ today = "0-0" }, { pitches = 0, k = 0 })
--   hud:hide_cards()                     -- at pitch release
--   hud:speed(142)                       -- when the ball reaches the plate
--   hud:popup("hit", { timing = 0.1, distance = 26, runs = 1 })  -- call at contact
--   hud:half_strip(Placar.half_lines(2, 1))
--   hud:final("win", { best = 45 })
--   hud:busy()                           -- true while a result or strip plays
--
-- popup data (all optional): timing (-1 very early .. 0 on time .. +1 very late; only
-- give it when there was a swing), distance, runs, third_out, subtitle, delay, name.

local I = require("beisebol_idioma")
local M = {}

local function hex(s: string): { number }
	return {
		tonumber(string.sub(s, 1, 2), 16) :: number / 255,
		tonumber(string.sub(s, 3, 4), 16) :: number / 255,
		tonumber(string.sub(s, 5, 6), 16) :: number / 255,
	}
end

local C = {
	panel = hex("0B1426"),
	row = hex("1A2A47"),
	line = hex("2E3F5E"),
	white = hex("FFFFFF"),
	muted = hex("9FB0CC"),
	yellow = hex("FFC928"),
	red = hex("E5383B"),
	green = hex("35C46A"),
	jac = hex("1FA463"),
	tuc = hex("F28C28"),
	black = hex("000000"),
}

local BOLD = 2
local LEFT, CENTER = 0, 1
local POP_IN, POP_HOLD, POP_OUT = 0.12, 1.0, 0.2
local HR_WIPE, HR_HOLD_END, HR_OUT = 0.25, 2.5, 0.2
local K_IN, K_HOLD, K_OUT = 0.15, 1.0, 0.2
local STRIP_IN, STRIP_HOLD, STRIP_OUT = 0.12, 1.4, 0.2
local CARD_IN, CARD_HOLD, CARD_OUT = 0.2, 3.0, 0.2

local function clamp(v: number, lo: number, hi: number): number
	return math.max(lo, math.min(hi, v))
end

-- Fade in, hold, fade out. Returns the alpha, or nil when not on screen.
local function envelope(age: number, i: number, hold: number, o: number): number?
	if age < 0 or age >= i + hold + o then
		return nil
	end
	if age < i then
		return age / i
	end
	if age < i + hold then
		return 1
	end
	return 1 - (age - i - hold) / o
end

-- "TUCANOS MARCAM..." lines for the start of the player's half.
function M.half_lines(inning: number, rival_runs: number): { { string } }
	local scored = "TUCANOS NÃO MARCAM"
	if rival_runs == 1 then
		scored = "TUCANOS MARCAM 1 CORRIDA"
	elseif rival_runs > 1 then
		scored = "TUCANOS MARCAM " .. rival_runs .. " CORRIDAS"
	end
	return {
		{ "ALTO DO " .. inning .. "º", scored },
		{ "BAIXO DO " .. inning .. "º", "SUA VEZ DE REBATER" },
	}
end

local Hud = {}
Hud.__index = Hud

-- Drawing --------------------------------------------------------------------

function Hud:_rect(x, y, w, h, c, a, radius)
	local s = self.s
	self.ui.draw_rect(self.ox + x * s, self.oy + y * s, w * s, h * s, c[1], c[2], c[3], a, (radius or 0) * s)
end

function Hud:_outline(x, y, w, h, c, a, radius, thick)
	local s, ui = self.s, self.ui
	if ui.draw_rect_outline then
		ui.draw_rect_outline(self.ox + x * s, self.oy + y * s, w * s, h * s, c[1], c[2], c[3], a, radius * s, thick * s)
	end
end

function Hud:_panel(x, y, w, h, a)
	self:_rect(x, y, w, h, C.panel, 0.92 * a, 10)
	self:_outline(x, y, w, h, C.line, a, 10, 2)
end

-- Vertical gradient, top colour c0 to bottom colour c1.
function Hud:_gradient(x, y, w, h, c0, c1, a)
	local s, ui = self.s, self.ui
	if ui.draw_rect_gradient then
		local drawn = ui.draw_rect_gradient(self.ox + x * s, self.oy + y * s, w * s, h * s,
			c0[1], c0[2], c0[3], a, c1[1], c1[2], c1[3], a, 1)
		if drawn ~= false then
			return
		end
	end
	for i = 0, 7 do
		local t = i / 7
		local c = { c0[1] + (c1[1] - c0[1]) * t, c0[2] + (c1[2] - c0[2]) * t, c0[3] + (c1[3] - c0[3]) * t }
		self:_rect(x, y + i * h / 8, w, h / 8, c, a)
	end
end

function Hud:_measure(text: string, size_px: number): (number, number)
	local ui = self.ui
	if ui.measure_text_px then
		local w, h = ui.measure_text_px(text, size_px, BOLD)
		if type(w) == "number" and w > 0 then
			return w, if type(h) == "number" and h > 0 then h else size_px
		end
	end
	return (utf8.len(text) or #text) * size_px * 0.55, size_px
end

-- Text in the box bx,by,bw,bh: centred vertically, shrunk to fit the width.
function Hud:_text(text: string, bx, by, bw, bh, size, c, a, align: number?)
	text = I.t(text)
	local s, ui = self.s, self.ui
	local mode = align or LEFT
	local px = size * s
	local tw, th = self:_measure(text, px)
	if tw > bw * s then
		px *= bw * s / tw
		tw, th = self:_measure(text, px)
	end
	local x = self.ox + (bx + (if mode == CENTER then bw / 2 else 0)) * s
	local y = self.oy + (by + bh / 2) * s - th / 2
	if ui.draw_text_px then
		if ui.draw_text_px(x, y, text, px, c[1], c[2], c[3], a, BOLD, mode) ~= false then
			return
		end
	end
	if ui.draw_text then
		ui.draw_text(if mode == CENTER then x - tw / 2 else x, y, text, c[1], c[2], c[3], a)
	end
end

function Hud:_clip(x, y, w, h)
	local s, ui = self.s, self.ui
	if ui.push_clip_rect and ui.pop_clip_rect then
		ui.push_clip_rect(self.ox + x * s, self.oy + y * s, math.max(0, w * s), math.max(0, h * s))
	end
end

function Hud:_unclip()
	local ui = self.ui
	if ui.push_clip_rect and ui.pop_clip_rect then
		ui.pop_clip_rect()
	end
end

-- True when the PNG was drawn. After many failures the file is taken as missing.
function Hud:_image(name: string, x, y, w, h, a): boolean
	local s, ui = self.s, self.ui
	if not ui.draw_image or (self.image_fails[name] or 0) >= 300 then
		return false
	end
	local ok, drawn = pcall(ui.draw_image, self.image_dir .. name, self.ox + x * s, self.oy + y * s, w * s, h * s, 1, 1, 1, a)
	if ok and drawn == true then
		self.image_fails[name] = 0
		return true
	end
	self.image_fails[name] = (self.image_fails[name] or 0) + 1
	return false
end

-- State ------------------------------------------------------------------------

function M.new(options: { image_dir: string? }?)
	local hud = setmetatable({
		image_dir = (options and options.image_dir) or "placar/",
		image_fails = {},
	}, Hud)
	hud:reset()
	return hud
end

function Hud:reset()
	self.t = 0
	self.state = {
		inning = 1, top = true, balls = 0, strikes = 0, outs = 0,
		runs_home = 0, runs_away = 0, line = { away = {}, home = {} },
		hits_home = 0, hits_away = 0,
	}
	self.pops = { balls = {}, strikes = {}, outs = {} }
	self.rolls = {}
	self:_clear()
	self.hidden = false
end

function Hud:_clear()
	self.result, self.strip, self.speed_show, self.card, self.over = nil, nil, nil, nil, nil
end

function Hud:update(dt: number)
	self.t += dt
end

function Hud:hide()
	self:_clear()
	self.hidden = true
end

function Hud:set_state(new)
	local st = self.state
	self.hidden = false
	for _, key in { "balls", "strikes", "outs" } do
		if new[key] ~= nil then
			for i = st[key] + 1, new[key] do
				self.pops[key][i] = self.t
			end
		end
	end
	for _, key in { "runs_home", "runs_away" } do
		if new[key] ~= nil and new[key] ~= st[key] then
			self.rolls[key] = { from = st[key], at = self.t }
		end
	end
	for key, value in new do
		st[key] = value
	end
end

function Hud:_result_end(): number
	local r = self.result
	return if r then math.max(self.t, r.at + r.length) else self.t
end

function Hud:_strip_end(): number
	local q = self.strip
	return if q then math.max(self.t, q.at + #q.lines * (STRIP_IN + STRIP_HOLD + STRIP_OUT)) else self.t
end

-- No pitch while this is true.
function Hud:busy(): boolean
	return self.t < math.max(self:_result_end(), self:_strip_end())
end

function Hud:popup(kind: string, data)
	data = data or {}
	local hit = kind == "hit" or kind == "weak" or kind == "homerun"
	local length = POP_IN + POP_HOLD + POP_OUT
	if kind == "homerun" then
		length = HR_HOLD_END + HR_OUT
	elseif kind == "strikeout" then
		length = K_IN + K_HOLD + K_OUT
	end
	self.hidden = false
	self.result = { kind = kind, data = data, at = self.t + (data.delay or (if hit then 0.4 else 0)), length = length }
end

function Hud:speed(kmh: number)
	self.speed_show = { kmh = math.floor(kmh + 0.5), at = self.t }
end

function Hud:cards(batter, pitcher)
	self.hidden = false
	self.card = { batter = batter or {}, pitcher = pitcher or {}, at = self.t, out_at = self.t + CARD_HOLD }
end

function Hud:hide_cards()
	local card = self.card
	if card then
		card.out_at = math.min(card.out_at, self.t)
	end
end

-- Waits for the result on screen to finish before it starts.
function Hud:half_strip(lines: { { string } })
	self.hidden = false
	self.strip = { lines = lines, at = self:_result_end() }
end

-- result: "win" or "loss". data: best (metres), and optionally line, runs_*, hits_*.
function Hud:final(result: string, data)
	self.hidden = false
	self.card = nil
	self.over = { result = result, data = data or {}, at = math.max(self:_result_end(), self:_strip_end()) }
end

-- Elements -----------------------------------------------------------------------

function Hud:_arrow(up: boolean)
	if self:_image(if up then "seta_cima.png" else "seta_baixo.png", 1748, 902, 20, 16, 1) then
		return
	end
	for i = 0, 7 do
		local w = 2.5 * (if up then i + 1 else 8 - i)
		self:_rect(1758 - w / 2, 902 + i * 2, w, 2, C.white, 1)
	end
end

-- Placar Liga V2 (arte do Leo): uma barra so, canto de baixo a direita. 890 x 204, em 1920x1080.
local BX, BY = 990, 840
local SMALL = 0.55 -- tamanho do placar; encolhe em direcao ao canto (AX, AY)
local AX, AY = 1880, 1044
local GLASS, GOLD = hex("161C2A"), hex("E8B84B")

function Hud:_team_row(y, abbr, color, runs_key)
	self:_rect(BX + 142, y + 9, 12, 72, color, 1, 6)
	self:_text(abbr, BX + 172, y, 150, 90, 50, C.white, 1)
	local runs, roll = self.state[runs_key], self.rolls[runs_key]
	local k = if roll then (self.t - roll.at) / 0.4 else 1
	if roll and k < 1 then
		self:_clip(BX + 340, y, 92, 90)
		self:_text(tostring(roll.from), BX + 340, y - 90 * k, 92, 90, 58, GOLD, 1, CENTER)
		self:_text(tostring(runs), BX + 340, y + 90 * (1 - k), 92, 90, 58, GOLD, 1, CENTER)
		self:_unclip()
	else
		self:_text(tostring(runs), BX + 340, y, 92, 90, 58, C.white, 1, CENTER)
	end
end

function Hud:_gem(cx, cy, r, c)
	for y = -r, r - 1, 2 do
		local w = r - math.abs(y + 1)
		self:_rect(cx - w, cy + y, w * 2, 2, c, 1)
	end
end

function Hud:_score_bug()
	local st = self.state
	-- o bloco da liga (esquerda) e uma imagem do jogo: aqui nao se pinta nada em cima dele
	self:_rect(BX + 126, BY, 764, 204, GLASS, 0.96, 12)
	self:_rect(BX + 126, BY, 3, 204, GOLD, 1)
	self:_team_row(BY + 8, "TUC", C.tuc, "runs_away")
	self:_rect(BX + 142, BY + 101, 282, 3, C.white, 0.9)
	self:_team_row(BY + 106, "JAC", C.jac, "runs_home")
	self:_rect(BX + 448, BY + 18, 2, 168, C.white, 0.9)
	-- entrada: seta para cima no alto, para baixo na parte de baixo
	for i = 0, 10 do
		local w = 3 * (if st.top then i + 1 else 11 - i)
		self:_rect(BX + 492 - w / 2, BY + 30 + i * 2, w, 2, GOLD, 1)
	end
	self:_text(tostring(st.inning), BX + 516, BY + 18, 50, 46, 44, C.white, 1)
	self:_text("COUNT", BX + 476, BY + 82, 80, 24, 20, C.muted, 1)
	self:_text(st.balls .. "-" .. st.strikes, BX + 476, BY + 108, 94, 56, 44, C.white, 1)
	self:_text("OUTS", BX + 582, BY + 82, 70, 24, 20, C.muted, 1)
	for i = 1, 2 do
		local x = BX + 576 + (i - 1) * 42
		self:_rect(x, BY + 122, 30, 30, C.muted, 1, 15)
		if st.outs < i then
			self:_rect(x + 4, BY + 126, 22, 22, GLASS, 1, 11)
		end
	end
	-- bases: acende dourado onde ha corredor
	local on = self.on or {}
	self:_gem(BX + 718, BY + 34, 18, if on[2] then GOLD else C.white)
	self:_gem(BX + 666, BY + 86, 18, if on[3] then GOLD else C.white)
	self:_gem(BX + 770, BY + 86, 18, if on[1] then GOLD else C.white)
	self:_rect(BX + 701, BY + 118, 34, 18, C.white, 1)
	for i = 0, 8 do
		self:_rect(BX + 701 + i * 2, BY + 136 + i * 2, 34 - i * 4, 2, C.white, 1)
	end
	self:_text("BASES", BX + 668, BY + 164, 100, 24, 20, C.muted, 1, CENTER)
	self:_rect(BX + 806, BY + 18, 2, 168, C.white, 0.9)
	-- velocidade do ultimo arremesso
	local v = self.speed_show
	local shown = v and self.t >= v.at and self.t - v.at < 6.0
	self:_text(if shown then tostring(v.kmh) else "--", BX + 810, BY + 30, 76, 50, 42, GOLD, 1, CENTER)
	self:_text("km/h", BX + 810, BY + 84, 76, 28, 22, C.muted, 1, CENTER)
	self:_text("ARREM.", BX + 810, BY + 126, 76, 24, 18, C.muted, 1, CENTER)
end

-- imagens do jogo (o vise.ui.draw_image nao desenha): chamar a cada tick enquanto o placar aparece
local pictures, said = {}, {}
local function sprite(file, tex, x, y, w, h)
	local key = pictures[tex]
	if not key then
		local ok, got, why = pcall(vise.gameui.picture_load, "placar/" .. file, tex)
		if ok and type(got) == "string" then
			key, pictures[tex] = got, got
		else
			if not said[tex] then
				said[tex] = true
				vise.log("[placar] imagem " .. file .. " ainda nao carregou: " .. tostring(if ok then why else got))
			end
			return
		end
	end
	vise.native.call("GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV", "u64,u32,f32,f32,f32,f32,f32,i32,i32,i32,i32,f32,f32,f32,f32->",
		key, vise.joaat(tex), x / 1920, y / 1080, w / 1920, h / 1080, 0.0, 255, 255, 255, 255, 0.0, 0.0, 1.0, 1.0)
end

function Hud:sprites()
	if self.hidden or (self.over and self.t >= self.over.at) then
		return
	end
	sprite("liga-bloco.png", "beisebol_liga", AX + (BX + 63 - AX) * SMALL, AY + (BY + 102 - AY) * SMALL, 126 * SMALL, 204 * SMALL)
	if self.dots then
		sprite("minimapa-base.png", "beisebol_minimapa", 1730, 200, 300, 300)
	end
end
function Hud:_cards()
	local card = self.card
	if not card then
		return
	end
	local age = self.t - card.at
	local fade = self.t - card.out_at
	if age < 0 or fade >= CARD_OUT then
		return
	end
	local k = clamp(age / CARD_IN, 0, 1)
	local a = k * (1 - clamp(fade / CARD_OUT, 0, 1))
	local slide = 40 * (1 - k)
	local b, p = card.batter, card.pitcher

	local x = -slide
	self:_panel(48 + x, 922, 420, 110, a)
	self:_rect(48 + x, 922, 10, 110, C.jac, a)
	self:_text("REBATEDOR", 76 + x, 930, 300, 24, 22, C.muted, a)
	self:_text((b.number or 24) .. "  " .. (b.name or "DICO VENTURA"), 76 + x, 956, 376, 38, 32, C.white, a)
	self:_text("HOJE: " .. (b.today or "0-0"), 76 + x, 998, 376, 26, 22, C.muted, a)

	x = slide
	self:_panel(1452 + x, 688, 420, 110, a)
	self:_rect(1452 + x, 688, 10, 110, C.tuc, a)
	self:_text("ARREMESSADOR", 1480 + x, 696, 300, 24, 22, C.muted, a)
	self:_text((p.number or 45) .. "  " .. (p.name or "NANDO SALGUEIRO"), 1480 + x, 722, 376, 38, 32, C.white, a)
	self:_text("ARREMESSOS: " .. (p.pitches or 0) .. " · K: " .. (p.k or 0), 1480 + x, 764, 376, 26, 22, C.muted, a)
end

local function popup_words(kind: string, data): (string, { number }, string?)
	local title, color, sub = "", C.white, nil
	if kind == "ball" then
		title, color = "BOLA", C.green
	elseif kind == "strike_looking" then
		title, color, sub = "STRIKE", C.yellow, "OLHOU E NÃO GIROU"
	elseif kind == "strike_swing" then
		title, color, sub = "STRIKE!", C.red, "GIROU NO VAZIO"
	elseif kind == "weak" then
		title, color, sub = "FRACA", C.red, "ELIMINADO · " .. math.floor(data.distance or 10) .. " m"
	elseif kind == "hit" then
		local runs = data.runs or 1
		title, color = "REBATIDA!", C.green
		sub = "+" .. runs .. (if runs == 1 then " CORRIDA · " else " CORRIDAS · ") .. math.floor(data.distance or 26) .. " m"
	elseif kind == "walk" then
		title, color, sub = "BASE POR BOLAS", C.green, "+1 CORRIDA"
	elseif kind == "out" then
		title, color = "ELIMINADO!", C.red
	end
	if data.third_out then
		title, color = "ELIMINADO!", C.red
	end
	return title, color, data.subtitle or sub
end

function Hud:_popup(data, kind, age)
	local a = envelope(age, POP_IN, POP_HOLD, POP_OUT)
	if not a then
		return
	end
	local dy = -16 * (1 - clamp(age / POP_IN, 0, 1))
	local title, color, sub = popup_words(kind, data)
	self:_panel(740, 96 + dy, 440, 136, a)
	self:_text(title, 740, 100 + dy, 440, 64, 52, color, a, CENTER)
	if sub then
		self:_text(sub, 740, 162 + dy, 440, 28, 22, C.white, a, CENTER)
	end
	if data.timing == nil then
		return
	end
	local err = clamp(data.timing, -1, 1)
	local third = 320 / 3
	self:_rect(800, 200 + dy, 320, 10, C.muted, a, 5)
	self:_rect(800 + third, 200 + dy, third, 10, C.green, a)
	self:_rect(clamp(800 + (err + 1) * 160 - 3, 800, 1114), 194 + dy, 6, 22, C.white, a)
	local active = if err < -1 / 3 then 1 elseif err > 1 / 3 then 3 else 2
	for i, label in { "CEDO", "NO PONTO", "ATRASADO" } do
		self:_text(label, 800 + (i - 1) * 110, 212 + dy, 100, 20, 18, if i == active then C.yellow else C.muted, a, CENTER)
	end
end

function Hud:_homerun(data, age)
	if self.art_banner then return end -- o texto da arte entra no lugar (sem nada escrito embaixo)
	if age < 0 or age >= HR_HOLD_END + HR_OUT then
		return
	end
	local a = 1 - clamp((age - HR_HOLD_END) / HR_OUT, 0, 1)
	self:_clip(460, 80, 1000 * clamp(age / HR_WIPE, 0, 1), 200)
	self:_gradient(460, 80, 1000, 200, C.row, C.panel, a)
	self:_rect(460, 80, 1000, 8, C.yellow, a)
	self:_rect(460, 272, 1000, 8, C.yellow, a)
	self:_text("HOME RUN!", 460, 92, 1000, 110, 96, C.yellow, a, CENTER)
	local metres = math.floor((data.distance or 45) * clamp(age, 0, 1) + 0.5)
	self:_text(metres .. " m", 460, 200, 1000, 48, 40, C.white, a, CENTER)
	local runs = data.runs or 2
	self:_text((data.name or "DICO VENTURA") .. " · +" .. runs .. (if runs == 1 then " CORRIDA" else " CORRIDAS"),
		460, 246, 1000, 26, 22, C.white, a, CENTER)
	self:_unclip()
end

function Hud:_strikeout(age)
	local a = envelope(age, 0.001, K_IN + K_HOLD, K_OUT)
	if not a then
		return
	end
	local size = 260 - 40 * clamp(age / K_IN, 0, 1)
	-- The K grows past its box while it shrinks into place, so the box is wider.
	self:_text("K", 836, 86, 260, 220, size, C.black, 0.6 * a, CENTER)
	self:_text("K", 830, 80, 260, 220, size, C.red, a, CENTER)
	self:_text("STRIKEOUT", 763, 303, 400, 40, 32, C.black, 0.6 * a, CENTER)
	self:_text("STRIKEOUT", 760, 300, 400, 40, 32, C.white, a, CENTER)
end

function Hud:_result()
	local r = self.result
	if not r then
		return
	end
	local age = self.t - r.at
	if r.kind == "homerun" then
		self:_homerun(r.data, age)
	elseif r.kind == "strikeout" then
		self:_strikeout(age)
	else
		self:_popup(r.data, r.kind, age)
	end
end

function Hud:_strip()
	local q = self.strip
	if not q or self.t < q.at then
		return
	end
	local step = STRIP_IN + STRIP_HOLD + STRIP_OUT
	local age = self.t - q.at
	local i = math.floor(age / step) + 1
	local line = q.lines[i]
	if not line then
		return
	end
	local a = envelope(age - (i - 1) * step, STRIP_IN, STRIP_HOLD, STRIP_OUT)
	if not a then
		return
	end
	self:_panel(660, 96, 600, 90, a)
	self:_text(line[1] or "", 660, 102, 600, 44, 32, C.yellow, a, CENTER)
	self:_text(line[2] or "", 660, 148, 600, 30, 22, C.white, a, CENTER)
end

function Hud:_final(vw, vh)
	local over = self.over
	local a = clamp((self.t - over.at) / 0.3, 0, 1)
	local st, d = self.state, over.data
	local line = d.line or st.line
	local away, home = line.away or {}, line.home or {}
	local won = over.result == "win"

	self.ui.draw_rect(0, 0, vw, vh, 0, 0, 0, 0.45 * a, 0)
	self:_panel(510, 300, 900, 420, a)
	self:_text(if won then "VITÓRIA!" else "DERROTA", 510, 316, 900, 70, 52, if won then C.yellow else C.red, a, CENTER)
	self:_text("FIM DE JOGO", 510, 386, 900, 30, 22, C.muted, a, CENTER)

	local first = math.max(#away, #home, 3) - 2
	for col = 0, 2 do
		self:_text(tostring(first + col), 890 + col * 100, 440, 90, 60, 22, C.muted, a, CENTER)
	end
	self:_text("C", 1210, 440, 90, 60, 22, C.yellow, a, CENTER)
	self:_text("R", 1300, 440, 90, 60, 22, C.muted, a, CENTER)

	local rows = {
		{ y = 500, name = "Tucanos de Vila Palmeira", color = C.tuc, innings = away,
			runs = d.runs_away or st.runs_away, hits = d.hits_away or st.hits_away },
		{ y = 570, name = "Jacarés de Porto Coral", color = C.jac, innings = home,
			runs = d.runs_home or st.runs_home, hits = d.hits_home or st.hits_home },
	}
	for _, row in rows do
		self:_rect(520, row.y + 2, 880, 62, C.row, a)
		self:_rect(520, row.y + 2, 10, 62, row.color, a)
		self:_text(row.name, 540, row.y, 330, 66, 32, C.white, a)
		for col = 0, 2 do
			local runs = row.innings[first + col]
			self:_text(if runs == nil then "-" else tostring(runs), 890 + col * 100, row.y, 90, 66, 32, C.white, a, CENTER)
		end
		self:_text(tostring(row.runs), 1210, row.y, 90, 66, 56, C.yellow, a, CENTER)
		self:_text(tostring(row.hits), 1300, row.y, 90, 66, 32, C.white, a, CENTER)
	end

	if d.best and d.best > 0 then
		self:_text("MELHOR REBATIDA: " .. math.floor(d.best + 0.5) .. " m", 510, 646, 900, 30, 22, C.white, a, CENTER)
	end
	self:_text("ENTER: JOGAR DE NOVO   ·   W A S D: SAIR", 510, 682, 900, 26, 22, C.muted, a, CENTER)
end

-- dots: { a, b, kind } em unidades de base a partir do home; kind = field, runner, me ou ball
function Hud:map(dots)
	self.dots = dots
end

-- Diamante no canto de cima: home embaixo, 1a a direita, 2a no alto, 3a a esquerda.
function Hud:_map()
	if not self.dots then
		return
	end
	-- home em (256, 410) da imagem de 512; cada base anda (119, -118) para um lado
	local f = 300 / 512
	local hx, hy = 1730, 200 + (410 - 256) * f
	-- foe = adversario (vermelho); team = seu time
	local look = { foe = { C.red, 9 }, team = { C.yellow, 8 }, runner = { C.yellow, 9 }, me = { C.yellow, 11 }, ball = { C.white, 6 } }
	for _, d in self.dots do
		local kind = look[d[3]]
		local a, b = clamp(d[1], -0.1, 1.45), clamp(d[2], -0.1, 1.45)
		local x, y = hx + (a - b) * 119 * f, hy - (a + b) * 118 * f
		local r = kind[2]
		self:_rect(x - r - 2, y - r - 2, r * 2 + 4, r * 2 + 4, C.white, 1, r + 2)
		self:_rect(x - r, y - r, r * 2, r * 2, kind[1], 1, r)
	end
end
-- so o mini mapa, para quando o placar esta escondido (arremesso e defesa)
function Hud:map_sprite()
	if self.dots then
		sprite("minimapa-base.png", "beisebol_minimapa", 1730, 200, 300, 300)
	end
end
function Hud:draw_map()
	local ui = vise and vise.ui
	if not ui or not ui.draw_rect or not ui.viewport_size then
		return
	end
	local vw, vh = ui.viewport_size()
	if not vw or vw <= 0 or vh <= 0 then
		return
	end
	self.ui = ui
	self.s = math.min(vw / 1920, vh / 1080)
	self.ox = (vw - 1920 * self.s) / 2
	self.oy = (vh - 1080 * self.s) / 2
	self:_map()
end

-- abertura com a logo enquanto a camera gira. t = segundos desde o inicio do giro
function Hud:intro(t: number)
	local ui = vise and vise.ui
	if not ui or not ui.draw_rect or not ui.viewport_size then
		return
	end
	local vw, vh = ui.viewport_size()
	if not vw or vw <= 0 or vh <= 0 then
		return
	end
	self.ui = ui
	self.s = math.min(vw / 1920, vh / 1080)
	self.ox = (vw - 1920 * self.s) / 2
	self.oy = (vh - 1080 * self.s) / 2
	if t < 0.5 then self.image_fails["logo_intro.png"] = 0 end
	local a = math.clamp((t - 0.5) / 0.8, 0, 1)
	local k = math.clamp((t - 5.0) / 0.8, 0, 1) -- depois de 5 s a logo vai para o canto
	k = k * k * (3 - 2 * k)
	ui.draw_rect(0, 0, vw, vh, 0.04, 0.07, 0.13, 0.45 * math.clamp(t / 0.8, 0, 1) * (1 - k))
	local zoom = 0.9 + 0.1 * a
	local w, h = 900 * zoom, 495 * zoom
	local x, y = 960 - w / 2, 500 - h / 2
	local sw, sh = 300, 165
	w, h = w + (sw - w) * k, h + (sh - h) * k
	x, y = x + (40 - x) * k, y + (880 - y) * k
	return self:_image("logo_intro.png", x, y, w, h, a)
end

function Hud:draw()
	local ui = vise and vise.ui
	if self.hidden or not ui or not ui.draw_rect or not ui.viewport_size then
		return
	end
	local vw, vh = ui.viewport_size()
	if not vw or vw <= 0 or vh <= 0 then
		return
	end
	self.ui = ui
	self.s = math.min(vw / 1920, vh / 1080)
	self.ox = (vw - 1920 * self.s) / 2
	self.oy = (vh - 1080 * self.s) / 2

	if self.over and self.t >= self.over.at then
		self:_final(vw, vh)
		return
	end
	local s, ox, oy = self.s, self.ox, self.oy
	self.s, self.ox, self.oy = s * SMALL, ox + AX * s * (1 - SMALL), oy + AY * s * (1 - SMALL)
	self:_score_bug()
	self.s, self.ox, self.oy = s, ox, oy
	self:_cards()
	self:_result()
	self:_strip()
	self:_map()
end

return M
