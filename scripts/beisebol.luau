-- Beisebol, prova 1: marca no mapa, circulo no campo e aviso "Jogar beisebol".
-- Aperte N para colocar o campo onde voce esta. O lugar fica salvo.
-- Desfazer: apagar este arquivo.

local Som = require("beisebol_som")
local Debug = require("debug_draw")
local Prompt = require("prompt_helpers")
local WorldNav = require("world_nav")
local Placar = require("placar_hud")
local Roupa = require("beisebol_roupa")
local Circulo = require("beisebol_circulo")
local I = require("beisebol_idioma")
local Menu = require("beisebol_menu")
local Taco = require("beisebol_taco")
local hud = Placar.new() -- imagens em scripts/placar/

-- textos da arte: HOME RUN e GRAND SLAM (sprite do jogo, como a logo)
local art = { pics = {}, show = nil, t = 0.0, test = false, said = {} }
function art.load(name)
    if art.pics[name] == nil then
        local ok, key, why = pcall(vise.gameui.picture_load, "placar/texto-" .. name .. ".png", "beisebol_" .. string.gsub(name, "-", "_"))
        if ok and type(key) == "string" then
            art.pics[name] = key
        elseif not art.said[name] then
            art.said[name] = true
            vise.log("[beisebol] texto " .. name .. " nao carregou: " .. tostring(if ok then why else key))
        end
    end
    return art.pics[name]
end
function art.start(name)
    if art.load(name) == nil then
        return false
    end
    art.show, art.t = name, 0.0
    vise.log("[beisebol] texto na tela: " .. name)
    return true
end
function art.draw(dt)
    if art.show == nil then
        return
    end
    art.t += dt
    if art.t > 4.0 then
        art.show = nil
        return
    end
    local a = math.min(art.t / 0.2, 1.0, (4.0 - art.t) / 0.5)
    local zoom = 1.0 + 0.35 * (1.0 - math.min(art.t / 0.25, 1.0)) -- chega grande e assenta
    vise.native.call("GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV", "u64,u32,f32,f32,f32,f32,f32,i32,i32,i32,i32,f32,f32,f32,f32->",
        art.pics[art.show], vise.joaat("beisebol_" .. string.gsub(art.show, "-", "_")), 0.5, 0.3, 1400 * zoom / 1920, 510 * zoom / 1080,
        0.0, 255, 255, 255, math.floor(math.clamp(a, 0.0, 1.0) * 255), 0.0, 0.0, 1.0, 1.0)
end

-- logo de abertura como sprite do jogo (o vise.ui.draw_image nao desenha nada neste jogo)
local logo_pic, logo_said = nil, false
local function logo(t)
    if logo_pic == nil then
        local ok, key, why = pcall(vise.gameui.picture_load, "placar/logo_intro.png", "beisebol_logo")
        if ok and type(key) == "string" then
            logo_pic = key
            vise.log("[beisebol] logo carregada: " .. key)
        else
            if not logo_said and t > 3.0 then
                logo_said = true
                vise.log("[beisebol] logo nao carregou: " .. tostring(if ok then why else key))
            end
            return
        end
    end
    local a = math.clamp((t - 0.5) / 0.8, 0.0, 1.0)
    local k = math.clamp((t - 5.0) / 0.8, 0.0, 1.0) -- depois de 5 s vai para o canto
    k = k * k * (3 - 2 * k)
    local w, h = (900 + (300 - 900) * k) * (0.9 + 0.1 * a), (495 + (165 - 495) * k) * (0.9 + 0.1 * a)
    local x, y = 960 + (190 - 960) * k, 500 + (962 - 500) * k -- centro
    vise.native.call("GRAPHICS::_DRAW_SCRIPT_SPRITE_WITH_UV", "u64,u32,f32,f32,f32,f32,f32,i32,i32,i32,i32,f32,f32,f32,f32->",
        logo_pic, vise.joaat("beisebol_logo"), x / 1920, y / 1080, w / 1920, h / 1080, 0.0, 255, 255, 255, math.floor(a * 255), 0.0, 0.0, 1.0, 1.0)
end

-- trilha do Leo: sorteia uma das 3. O arquivo ja vem com o volume normal nos 10 s do giro e baixo depois.
local music = { id = nil, n = 1, check = 0.0 }
function music.stop()
    if music.id then
        -- audio.play nao devolve um numero para parar: toca silencio por cima e a trilha e cortada
        pcall(vise.audio.play, "sons_beisebol/silencio.wav")
        music.id = nil
    end
end
function music.start()
    music.stop()
    music.n = math.random(3)
    local ok, id, why = pcall(vise.audio.play, "sons_beisebol/trilha" .. music.n .. ".wav")
    music.id = if ok then id else nil
    music.check = 0.0
    vise.log("[beisebol] trilha " .. music.n .. ": " .. tostring(if ok then id else why or id))
end
function music.tick(dt) -- quando a musica acaba, ela volta ja baixinha
    if music.id == nil then
        return
    end
    music.check += dt
    if music.check < 1.0 then
        return
    end
    music.check = 0.0
    local ok, on = pcall(vise.audio.playing, music.id)
    if ok and on == false then
        local ok2, id = pcall(vise.audio.play, "sons_beisebol/trilha" .. music.n .. "_baixa.wav")
        music.id = if ok2 then id else nil
    end
end

-- home run: a musica sobe (ou comeca) e volta a ficar baixa quando a comemoracao acaba
function music.boost()
    music.stop()
    local ok, id = pcall(vise.audio.play, "sons_beisebol/trilha" .. music.n .. ".wav")
    music.id = if ok then id else nil
    music.check, music.high = 0.0, vise.time.clock()
end
function music.calm(busy)
    if music.high == nil or busy or vise.time.clock() - music.high < 6.0 then
        return
    end
    music.high = nil
    music.stop()
    local ok, id = pcall(vise.audio.play, "sons_beisebol/trilha" .. music.n .. "_baixa.wav")
    music.id = if ok then id else nil
end

local KEY = "N"
local HOLD = 1.5   -- segundos segurando a tecla
local RADIUS = 2.5 -- metros
local SAVE = "beisebol_campo"

local field, blip, prompt = nil, nil, nil
local held, placed, greeted = 0.0, false, false
local last = vise.time.clock()
local warned = false

local function note(text, seconds)
    if type(vise.gameui) == "table" and type(vise.gameui.notice) == "function" then
        pcall(vise.gameui.notice, "tip", I.t("Beisebol"), I.t(text), nil, seconds or 5)
    end
    vise.log("[beisebol] " .. text)
end

local function drop_prompt()
    if prompt ~= nil then
        Prompt.remove(prompt)
        prompt = nil
    end
end

local function set_blip()
    if blip ~= nil then
        WorldNav.remove_blip(blip)
    end
    blip = nil
    if field then
        -- icone nosso (o rebatedor do pacote de arte), com nome no mapa; se o jogo recusar, fica o ponto comum
        local fine, why = pcall(function()
            local GameUI = require("game_ui")
            local sprite, e1 = GameUI.map.sprite("leonida_baseball", { image = "placar/icone-campo.png" })
            if not sprite then
                return "icone: " .. tostring(e1)
            end
            local style, e2 = GameUI.map.style("leonida_baseball_campo", { sprite = sprite })
            if not style then
                return "estilo: " .. tostring(e2)
            end
            local id, e3 = GameUI.blip({ coords = { field.x, field.y, field.z }, style = style, text = "Leonida Baseball" })
            blip = id
            return if id then "icone proprio" else "ponto: " .. tostring(e3)
        end)
        vise.log("[beisebol] mapa: " .. tostring(why))
        if blip == nil then
            blip = WorldNav.add_coord_blip(field.x, field.y, field.z)
        end
    end
    if field and blip == nil then
        vise.log("[beisebol] a marca no mapa nao foi criada")
    end
end

local function circle()
    if Circulo.show(field.x, field.y, field.z + 0.01) then
        return
    end
    local n = 32
    for i = 0, n - 1 do
        local a, b = i / n * 2 * math.pi, (i + 1) / n * 2 * math.pi
        Debug.line(
            { field.x + math.cos(a) * RADIUS, field.y + math.sin(a) * RADIUS, field.z + 0.05 },
            { field.x + math.cos(b) * RADIUS, field.y + math.sin(b) * RADIUS, field.z + 0.05 },
            { color = "yellow", thickness = 3 })
    end
end

-- Prova 2: arremessador e bola ------------------------------------------------

local NONE = string.rep("\0", 16)
-- modelos que o mod de tenis ja cria no jogo (a bola de tenis faz o papel da de beisebol)
local PITCHER = vise.mm3_64("a_m_x_aa_activeweartennis_sport_mixed_mid_00")
local PITCH_RATE = 1.4  -- "Baseball Pitching" do Mixamo (x10): solta no quadro 61 de 155
local RELEASE = 61 / 30 / PITCH_RATE -- segundos do comeco do arremesso ate a bola sair da mao
local THROW = 155 / 30 / PITCH_RATE  -- duracao do arremesso inteiro
local BALL = vise.mm3_64("prop_am_baseball_ball_01a")
local DISTANCE, FLIGHT, PAUSE = 12.0, 1.1, 2.5
-- campo marcado pelo Leo com o beisebol_marcas (z = chao)
local HOME = { x = -3346.83, y = 4124.44, z = 29.72 }
local MOUND = { x = -3333.69, y = 4137.85, z = 30.05 }
local MARKED_FLIGHT = 1.3 -- o arremesso percorre uns 19 m
-- onde a bola cai (m) e o angulo de saida (graus); o limite do campo fica a 76-87 m
local HITS_MARKED = { homerun = { 95.0, 33.0 }, hit = { 40.0, 24.0 }, weak = { 14.0, 8.0 } }
local HITS_SMALL = { homerun = { 45.0, 33.0 }, hit = { 26.0, 24.0 }, weak = { 10.0, 8.0 } }

-- o taco em relacao a mao direita (medido no jogo): origem e direcao no referencial do osso
local BAT_ORIGIN, BAT_AXIS = { 0.018, -0.201, -0.061 }, { 0.237, 0.967, 0.089 }
-- onde o taco atravessa a linha do arremesso, a partir do Jason: direita, frente, altura
local HIT_RIGHT, HIT_FRONT, HIT_UP = -0.23, 0.77, 0.0 -- medido no jogo em 5 tacadas
local GRAVITY, BALL_RADIUS = 9.8, 0.04

-- distancia da bola ao pedaco do taco que rebate, e a que distancia da origem do taco
local function bat_gap(me, bx, by, bz)
    local function at(t)
        return vise.native.call("PED::GET_PED_BONE_COORDS", "h,u32,v3->v3", me, vise.joaat("SKEL_R_Hand"),
            BAT_ORIGIN[1] + BAT_AXIS[1] * t, BAT_ORIGIN[2] + BAT_AXIS[2] * t, BAT_ORIGIN[3] + BAT_AXIS[3] * t)
    end
    local ax, ay, az = at(0.35)
    local cx, cy, cz = at(0.95)
    local dx, dy, dz = cx - ax, cy - ay, cz - az
    local u = math.clamp(((bx - ax) * dx + (by - ay) * dy + (bz - az) * dz) / math.max(dx * dx + dy * dy + dz * dz, 0.001), 0, 1)
    return math.sqrt((ax + dx * u - bx) ^ 2 + (ay + dy * u - by) ^ 2 + (az + dz * u - bz) ^ 2), 0.35 + 0.6 * u
end

-- a bola rebatida: sai com a velocidade que faz cair a "carry" metros
local function launch(x, y, z, ground, dx, dy, carry, angle)
    local a = math.rad(angle)
    local h = math.max(z - ground, 0.2)
    local v = math.sqrt(GRAVITY * carry * carry / (2 * math.cos(a) ^ 2 * (h + carry * math.tan(a))))
    local flat = v * math.cos(a)
    return { x = x, y = y, z = z, vx = dx * flat, vy = dy * flat, vz = v * math.sin(a), ground = ground + BALL_RADIUS,
        ox = x, oy = y, time = 0.0, still = 0.0, landed = false, rolling = false, done = false }
end

local function mark_landing(b)
    local d = math.sqrt((b.x - b.ox) ^ 2 + (b.y - b.oy) ^ 2)
    for i = 0, 15 do
        local a, c = i / 16 * 2 * math.pi, (i + 1) / 16 * 2 * math.pi
        Debug.line({ b.x + math.cos(a) * 0.8, b.y + math.sin(a) * 0.8, b.ground }, { b.x + math.cos(c) * 0.8, b.y + math.sin(c) * 0.8, b.ground },
            { color = "orange", thickness = 3, seconds = 5 })
    end
    Debug.text({ b.x, b.y, b.ground + 1.0 }, string.format("%.0f m", d), { color = "orange", seconds = 5 })
    vise.log(string.format("[beisebol] bola caiu a %.1f m em %.1f %.1f", d, b.x, b.y))
end

-- voa, quica, rola e para
local function fly(b, dt)
    local px, py, pz = b.x, b.y, b.z
    local left = dt
    while left > 0.0001 do
        local step = math.min(left, 1 / 60)
        left -= step
        if not b.rolling then
            b.vz -= GRAVITY * step
        else
            local speed = math.sqrt(b.vx * b.vx + b.vy * b.vy)
            local keep = if speed > 0 then math.max(speed - 5.0 * step, 0) / speed else 0
            b.vx *= keep
            b.vy *= keep
        end
        b.x += b.vx * step
        b.y += b.vy * step
        b.z += b.vz * step
        if b.z <= b.ground and b.vz <= 0 then
            b.z = b.ground
            if not b.landed then
                b.landed = true
                mark_landing(b)
            end
            if -b.vz > 1.5 then
                b.vz = -b.vz * 0.45
                b.vx *= 0.7
                b.vy *= 0.7
            else
                b.vz, b.rolling = 0.0, true
            end
        end
    end
    Debug.line({ px, py, pz }, { b.x, b.y, b.z }, { color = "white", thickness = 2, seconds = 1.0 })
    b.time += dt
    if b.rolling and b.vx * b.vx + b.vy * b.vy < 0.1 then
        b.still += dt
    end
    b.done = b.still > 1.0 or b.time > 9.0
end

local UNARMED = 0x5595784F
local bat = 2824227162 -- taco de beisebol; a tecla B troca por outro
do
    local ok, saved = pcall(vise.storage.get, "beisebol_taco")
    if ok and type(saved) == "number" then
        bat = saved
    end
end

local function give_bat(me)
    if bat == nil then
        return
    end
    if vise.native.call("WEAPON::IS_PED_CARRYING_WEAPON", "h,u32->b", me, bat) ~= true then
        vise.native.call("VISE::_GIVE_ITEM_TO_PED", "h,u32,i32,i32->i32", me, bat, 1, 0)
    end
    vise.native.call("WEAPON::SET_CURRENT_PED_WEAPON", "h,u32,b,i32,b,b,i32->", me, bat, true, 0, false, false, 0)
end

-- botao do controle (nomes do Xbox: A = xis, B = circulo, X = quadrado, Y = triangulo)
local function pad(name)
    local ok, down = pcall(vise.input.pad_just_pressed, name)
    if ok and down == true then
        vise.log("[controle] " .. name)
        return true
    end
    return false
end

local function pad_held(name)
    local ok, down = pcall(vise.input.pad_is_down, name)
    return ok and down == true
end

-- de onde veio o clique (para o registro), ou nil
local held_click = false
local function swing_pressed()
    local from = nil
    local down = vise.input.is_down(1) == true
    if vise.input.just_pressed(1) == true or (down and not held_click) then
        from = "mouse"
    end
    held_click = down
    if vise.input.just_pressed("SPACE") == true then
        from = from or "espaco"
    end
    if pad("A") then
        from = from or "xis"
    end
    for _, name in ipairs({ "INPUT_ATTACK", "INPUT_MELEE_ATTACK_LIGHT" }) do
        local ok, hit = pcall(vise.native.call, "PAD::IS_CONTROL_JUST_PRESSED", "i32,u32->b", 0, vise.joaat(name))
        local ok2, hit2 = pcall(vise.native.call, "PAD::IS_DISABLED_CONTROL_JUST_PRESSED", "i32,u32->b", 0, vise.joaat(name))
        if (ok and hit == true) or (ok2 and hit2 == true) then
            from = from or name
        end
    end
    return from
end

local game = nil

-- tacada propria (mods/stream/addon/custom@beisebol.zcd)
local SWING_RATE = 2.0                  -- captura de movimento, tocada no dobro da velocidade
local CONTACT = 0.457                   -- segundos do clique ate o taco atravessar a linha do arremesso (medido no jogo)

local function swing(me)
    local ok, res, why = pcall(vise.anim.play, me, "custom@beisebol", "tacada", { blend_in = 0.0, blend_out = 0.0, rate = SWING_RATE })
    if not (ok and res ~= nil and res ~= false) then
        vise.log("[beisebol] a tacada nao tocou: " .. tostring(why or res))
    end
end

-- arremessador: espera parado e arremessa (custom@beisebol_espera e custom@beisebol_arremesso)
-- vira o arremessador para o rebatedor; side = graus para a direita
local function aim_pitcher(ped, side)
    local me = vise.native.call("PLAYER::PLAYER_PED_ID", "->h")
    local x, y = vise.native.call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
    local bx, by = vise.native.call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", me, true)
    vise.native.call("ENTITY::SET_ENTITY_HEADING", "h,f32->", ped, (math.atan2(-(bx - x), by - y) - math.rad(side)) % (2 * math.pi))
end

local function pitcher_wait(ped)
    aim_pitcher(ped, 0)
    pcall(vise.anim.play, ped, "custom@beisebol_x08", "c", { blend_in = 0.0, blend_out = 0.0, loop = true, timeout = 1.0 })
end

local function pitcher_throw(ped)
    aim_pitcher(ped, 90) -- a captura lanca para o lado esquerdo do corpo
    local ok, res, why = pcall(vise.anim.play, ped, "custom@beisebol_x10", "c", { blend_in = 0.0, blend_out = 0.0, rate = PITCH_RATE, timeout = 1.0 })
    if not (ok and res ~= nil and res ~= false) then
        vise.log("[beisebol] o arremesso nao tocou: " .. tostring(why or res))
    end
end

-- posicao de rebatida enquanto espera a bola
local function ready(me, blend)
    pcall(vise.anim.play, me, "custom@beisebol_base", "posicao", { blend_in = 0.0, blend_out = 0.0, loop = true, timeout = 1.0 })
end

-- capturas convertidas (mods/stream/addon/custom@beisebol_xNN.zcd); o numero e o da previa.
-- So carregam quando o jogo reabre; antes disso tocar nao faz nada.
local anims = { mine = {}, missing = {} }

function anims.play(ped, n, loop)
    local dict = string.format("custom@beisebol_x%02d", n)
    local ok, res, why = pcall(vise.anim.play, ped, dict, "c", { blend_in = 0.0, blend_out = 0.0, loop = loop == true, timeout = 1.0 })
    if not (ok and res ~= nil and res ~= false) and not anims.missing[n] then
        anims.missing[n] = true
        vise.log("[anim] " .. n .. " nao tocou: " .. tostring(why or res))
    end
end

function anims.stop(ped, n)
    pcall(vise.anim.stop, ped, string.format("custom@beisebol_x%02d", n), "c", 0.0)
end

-- no Jason: lembra o que tocou, para parar antes de correr ou sair
function anims.me(me, n)
    anims.mine[n] = true
    anims.play(me, n)
end

function anims.clear(me)
    for n in pairs(anims.mine) do
        anims.stop(me, n)
    end
    table.clear(anims.mine)
end

local function relax()
    local me = vise.native.call("PLAYER::PLAYER_PED_ID", "->h")
    anims.clear(me)
    pcall(vise.anim.stop, me, "custom@beisebol", "tacada", 0.0)
    pcall(vise.anim.stop, me, "custom@beisebol_base", "posicao", 0.0)
end

-- de lado para o arremessador: ele fica a esquerda do Jason
local function stance(me)
    local heading = math.atan2(-game.fy, -game.fx)
    vise.native.call("ENTITY::SET_ENTITY_HEADING", "h,f32->", me, heading % (2 * math.pi))
    return -math.sin(heading), math.cos(heading)
end

local function valid(h)
    return type(h) == "string" and h ~= NONE and vise.native.handle_valid(h) == true
        and vise.native.call("ENTITY::DOES_ENTITY_EXIST", "h->b", h) == true
end

local function remove(h, name)
    if valid(h) then
        vise.native.call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true)
        vise.native.call(name, "buf->", buffer.fromstring(h))
    end
end

-- camera do home run: segue a bola e volta sozinha. Fica fora do "game" para nunca se perder -----
local cam = { id = nil, time = 0.0, ground = 0.0 }

function cam.drop()
    if cam.id == nil then
        return
    end
    pcall(vise.native.call, "CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", false, false, 0, true, false, 0)
    pcall(vise.native.call, "CAMERA::DESTROY_CAM", "i32,b->", cam.id, false)
    cam.id, cam.intro = nil, false -- sem isto o menu de inicio esperaria o giro para sempre
    vise.log(string.format("[camera] voltou ao Jason depois de %.1f s", cam.time))
end

function cam.start()
    cam.drop()
    local id = vise.native.call("CAMERA::CREATE_CAMERA", "u32,b->i32", 0x19286A9, false)
    if type(id) ~= "number" or id <= 0 then
        vise.log("[camera] o jogo nao criou a camera")
        return
    end
    cam.id, cam.time, cam.ground, cam.new, cam.intro = id, 0.0, 0.0, true, false
    cam.wide, cam.idle = false, 0.0
    cam.cine, cam.yaw, cam.px, cam.fx = false, nil, nil, nil
    cam.bat = false
end

-- a camera de rebatida fica parada e nao segura o jogo
function cam.busy()
    return cam.id ~= nil and not cam.bat
end

-- atras do home, deslocada para a direita: o arremessador fica no meio da tela e o Jason a esquerda
local function batting()
    local ux, uy = -3333.69 - HOME.x, 4137.85 - HOME.y -- rumo ao monte do arremessador
    local n = math.sqrt(ux * ux + uy * uy)
    ux, uy = ux / n, uy / n
    local side = 1.1 -- metros para a direita; mais = Jason mais para a esquerda
    local px, py, pz = HOME.x - ux * 3.6 + uy * side, HOME.y - uy * 3.6 - ux * side, HOME.z + 1.85
    local dx, dy, dz = -3333.69 - px, 4137.85 - py, HOME.z + 0.9 - pz
    vise.native.call("CAMERA::SET_CAM_COORD", "i32,v3,b->", cam.id, px, py, pz, false)
    vise.native.call("CAMERA::SET_CAM_ROT", "i32,v3,i32,b->", cam.id, math.atan2(dz, math.sqrt(dx * dx + dy * dy)), 0.0, math.atan2(-dx, dy) % (2.0 * math.pi), 2, false)
end

-- abertura: uma volta completa no campo enquanto os jogadores carregam
local function orbit()
    local cx, cy = (HOME.x - 3304.58) / 2, (HOME.y + 4162.56) / 2 -- meio entre o home e a 2a base
    local angle = -math.pi / 2 + 2.0 * math.pi * math.min(cam.time / 10.0, 1.0)
    local px, py, pz = cx + math.cos(angle) * 55.0, cy + math.sin(angle) * 55.0, HOME.z + 20.0
    local dx, dy, dz = cx - px, cy - py, HOME.z - pz
    vise.native.call("CAMERA::SET_CAM_COORD", "i32,v3,b->", cam.id, px, py, pz, false)
    vise.native.call("CAMERA::SET_CAM_ROT", "i32,v3,i32,b->", cam.id, math.atan2(dz, math.sqrt(dx * dx + dy * dy)), 0.0, math.atan2(-dx, dy) % (2.0 * math.pi), 2, false)
end

local function show_cam()
    if cam.new then
        cam.new = nil
        vise.native.call("CAMERA::SET_CAM_ACTIVE", "i32,b->", cam.id, true)
        vise.native.call("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", true, false, 0, true, false, 0)
    end
end

-- vista alta e parada atras do home: o campo todo, com os corredores (sobe em 1,2 s)
local function overhead()
    local ux, uy = -3307.08 - HOME.x, 4168.29 - HOME.y -- rumo a 2a base
    local n = math.sqrt(ux * ux + uy * uy)
    ux, uy = ux / n, uy / n
    local k = math.min(cam.time / 1.2, 1.0)
    k = k * k * (3.0 - 2.0 * k)
    local back, high, ahead = 6.0 + 16.0 * k, 4.0 + 44.0 * k, 20.0 + 16.0 * k
    local px, py, pz = HOME.x - ux * back, HOME.y - uy * back, HOME.z + high
    vise.native.call("CAMERA::SET_CAM_COORD", "i32,v3,b->", cam.id, px, py, pz, false)
    cam.yaw = math.atan2(-ux, uy) % (2.0 * math.pi)
    vise.native.call("CAMERA::SET_CAM_ROT", "i32,v3,i32,b->", cam.id, math.atan2(-high, back + ahead), 0.0, cam.yaw, 2, false)
end

-- home run, depois da bola: camera de cinema que acompanha o Jason baixa, de frente e um pouco de lado
local function cinema(dt)
    local me = vise.native.call("PLAYER::PLAYER_PED_ID", "->h")
    local x, y, z = vise.native.call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", me, true)
    local dir = game.run and game.run.dir
    local tx, ty = dir and dir[1] or cam.fx or 0.0, dir and dir[2] or cam.fy or 1.0
    local turn = math.min(dt * 1.5, 1.0) -- vira devagar nas quinas
    cam.fx = cam.fx and cam.fx + (tx - cam.fx) * turn or tx
    cam.fy = cam.fy and cam.fy + (ty - cam.fy) * turn or ty
    local a = math.atan2(cam.fy, cam.fx) + 0.65
    local gx, gy = x + math.cos(a) * 6.0, y + math.sin(a) * 6.0
    local follow = math.min(dt * 6.0, 1.0)
    if cam.px == nil then
        cam.px, cam.py = gx, gy
    end
    cam.px, cam.py = cam.px + (gx - cam.px) * follow, cam.py + (gy - cam.py) * follow
    local pz = z + 0.2
    local dx, dy, dz = x - cam.px, y - cam.py, z + 0.3 - pz
    cam.yaw = math.atan2(-dx, dy) % (2.0 * math.pi)
    vise.native.call("CAMERA::SET_CAM_COORD", "i32,v3,b->", cam.id, cam.px, cam.py, pz, false)
    vise.native.call("CAMERA::SET_CAM_ROT", "i32,v3,i32,b->", cam.id, math.atan2(dz, math.sqrt(dx * dx + dy * dy)), 0.0, cam.yaw, 2, false)
end

-- chamada direto a cada tick: se o resto do mod falhar, o limite de tempo ainda devolve a camera
function cam.update(dt)
    if cam.id == nil then
        return
    end
    cam.time += dt
    if cam.bat then
        if game == nil or game.done or game.run ~= nil or game.fielding ~= nil then
            cam.drop()
            return
        end
        batting()
        show_cam()
        return
    end
    if cam.intro then
        -- acaba na volta completa; se os defensores demorarem, continua ate 14 s no maximo
        if game == nil or cam.time > 14.0 or (cam.time >= 10.0 and #game.fielders >= 7) then
            cam.drop()
            return
        end
        orbit()
        show_cam()
        logo(cam.time)
        return
    end
    if cam.wide then
        -- fica ate a jogada acabar (corredor parado e sem disputa), com um limite de seguranca
        local busy = game ~= nil and (game.run ~= nil or game.fielding ~= nil)
        cam.idle = if busy then 0.0 else cam.idle + dt
        if game == nil or cam.idle > 1.2 or cam.time > 40.0 then
            cam.drop()
            return
        end
        if cam.cine then
            cinema(dt)
        else
            overhead()
        end
        show_cam()
        return
    end
    local b = game and game.hit
    if b and b.landed then
        cam.ground += dt
    end
    if b == nil or b.done or cam.ground > 1.5 or cam.time > 7.0 then
        if game ~= nil and game.run ~= nil then -- home run: depois da bola, cinema no Jason
            cam.wide, cam.cine, cam.time = true, true, 0.0
        else
            cam.drop()
        end
        return
    end
    -- atras da bola, do lado do home, olhando para ela
    local hx, hy = b.x - HOME.x, b.y - HOME.y
    local h = math.max(math.sqrt(hx * hx + hy * hy), 0.001)
    local px, py, pz = b.x - hx / h * 9.0, b.y - hy / h * 9.0, math.max(b.z + 2.5, b.ground + 3.0)
    local dx, dy, dz = b.x - px, b.y - py, b.z - pz
    vise.native.call("CAMERA::SET_CAM_COORD", "i32,v3,b->", cam.id, px, py, pz, false)
    vise.native.call("CAMERA::SET_CAM_ROT", "i32,v3,i32,b->", cam.id, math.atan2(dz, math.sqrt(dx * dx + dy * dy)), 0.0, math.atan2(-dx, dy) % (2.0 * math.pi), 2, false)
    if cam.new then
        cam.new = nil
        vise.native.call("CAMERA::SET_CAM_ACTIVE", "i32,b->", cam.id, true)
        vise.native.call("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", true, false, 0, true, false, 0)
        vise.log("[camera] seguindo a bola")
    end
end

local function stop_game(text)
    cam.drop()
    if game == nil then
        return
    end
    if game.pitching then
        vise.events.emit("beisebol.encerrar", {})
    end
    pcall(remove, game.ped, "PED::DELETE_PED")
    pcall(remove, game.ball, "OBJECT::DELETE_OBJECT")
    for _, m in ipairs(game.fielders or {}) do
        pcall(remove, m.ped, "PED::DELETE_PED")
    end
    for _, m in ipairs(game.mates or {}) do
        pcall(remove, m.ped, "PED::DELETE_PED")
    end
    game = nil
    Roupa.restore()
    hud:hide()
    relax()
    if text then
        note(text, 4)
    end
end

-- regras da partida: 3 entradas, o jogador rebate embaixo, o adversario e sorteado -----------
local function rival_runs()
    local r = math.random()
    return if r < 0.4 then 0 elseif r < 0.7 then 1 elseif r < 0.9 then 2 else 3
end

local function show_state()
    local m = game.match
    hud:set_state({ inning = m.inning, top = false, balls = m.balls, strikes = m.strikes, outs = math.min(m.outs, 2),
        runs_home = m.home, runs_away = m.away, line = { away = m.line_away, home = m.line_home },
        hits_home = m.hits_home, hits_away = m.hits_away })
end

local function finish()
    local m = game.match
    game.done = true
    show_state()
    hud:final(if m.home > m.away then "win" else "loss", { best = m.best })
    vise.log(string.format("[beisebol] fim de jogo %d x %d", m.home, m.away))
end

-- um corredor cruzou o home
local function score_run()
    local m = game.match
    if game.done then
        return
    end
    m.home += 1
    m.line_home[m.inning] += 1
    show_state()
    note("PONTO! " .. m.home .. " x " .. m.away, 3)
    vise.log(string.format("[beisebol] ponto no home: %d x %d", m.home, m.away))
    if not game.bat_first and m.inning >= m.innings and m.home > m.away then
        finish()
    end
end

-- fim da parte de cima: o que o adversario marcou
local function rival_done(r)
    local m = game.match
    m.away += r
    m.line_away[m.inning] = r
    m.hits_away += r + math.random(0, 1)
    if game.bat_first then -- o adversario fecha a entrada; a proxima comeca com voce rebatendo
        if m.inning >= m.innings and m.home ~= m.away then
            finish()
            return
        end
        m.inning += 1
        m.balls, m.strikes, m.outs = 0, 0, 0
    else
        hud:half_strip(Placar.half_lines(m.inning, r))
        if m.inning >= m.innings and m.home > m.away then
            finish()
            return
        end
    end
    m.line_home[m.inning] = 0
    show_state()
end

local function next_inning()
    local m = game.match
    m.inning += 1
    m.balls, m.strikes, m.outs = 0, 0, 0
    if game.hits == HITS_MARKED then -- no campo marcado voce arremessa essa parte
        m.line_away[m.inning] = 0
        m.line_home[m.inning] = 0
        game.pitch_due = true
        show_state()
    else
        rival_done(rival_runs())
    end
end

-- cena curta entre uma coisa e outra: camera girando perto do jogador (da para ver a roupa) e um letreiro
local show = nil

local function show_end()
    local s = show
    if s == nil then
        return
    end
    show = nil
    if s.id then
        vise.native.call("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", false, false, 0, true, false, 0)
        vise.native.call("CAMERA::DESTROY_CAM", "i32,b->", s.id, false)
    end
    return s.after
end

local function show_aim(dt)
    local s = show
    s.t += dt
    if s.swap then -- tela fechada: troca o visual por tras e so abre quando terminar
        if not s.asked and s.t >= 0.4 then
            s.asked = true
            Roupa.next()
        end
        s.held = (s.held or 0.0) + dt
        if s.asked and Roupa.busy() and s.held < 15.0 then
            s.t = math.min(s.t, s.seconds - 0.5)
        end
    end
    local me = vise.native.call("PLAYER::PLAYER_PED_ID", "->h")
    local x, y, z = vise.native.call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", me, true)
    if s.id then
        local angle = s.base - 0.7 + 1.4 * math.min(s.t / s.seconds, 1.0)
        local radius = 3.6 - 1.0 * math.min(s.t / s.seconds, 1.0)
        local px, py, pz = x + math.cos(angle) * radius, y + math.sin(angle) * radius, z + 0.45
        local dx, dy, dz = x - px, y - py, z + 0.05 - pz
        vise.native.call("CAMERA::SET_CAM_COORD", "i32,v3,b->", s.id, px, py, pz, false)
        vise.native.call("CAMERA::SET_CAM_ROT", "i32,v3,i32,b->", s.id, math.atan2(dz, math.sqrt(dx * dx + dy * dy)), 0.0, math.atan2(-dx, dy) % (2 * math.pi), 2, false)
    end
    if s.t >= s.seconds then
        local after = show_end()
        if after then
            after()
        end
    end
end

-- pause = o jogo espera a cena acabar; after = o que vem depois dela
local function transition(title, subtitle, seconds, pause, after)
    show_end()
    cam.drop()
    local id = vise.native.call("CAMERA::CREATE_CAMERA", "u32,b->i32", 0x19286A9, false)
    if type(id) ~= "number" or id <= 0 then
        id = nil
    end
    show = { id = id, t = 0.0, seconds = seconds, pause = pause, after = after, title = title, subtitle = subtitle,
        base = math.atan2(game.fy, game.fx) }
    show_aim(0.0)
    if id then
        vise.native.call("CAMERA::SET_CAM_ACTIVE", "i32,b->", id, true)
        vise.native.call("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", true, false, 0, true, false, 0)
    end
    vise.log("[beisebol] cena: " .. title)
end

local function show_card()
    local s, ui = show, vise.ui
    local vw, vh = ui.viewport_size()
    if not vw or vw <= 0 then
        return
    end
    local k = math.min(vw / 1920, vh / 1080)
    local slide = math.min(s.t / 0.35, (s.seconds - s.t) / 0.35, 1.0)
    slide = math.max(slide, 0.0)
    if s.swap then -- cobre tudo enquanto o batedor troca
        local alpha = math.clamp(math.min(s.t / 0.3, (s.seconds - s.t) / 0.4), 0.0, 1.0)
        ui.draw_rect(0, 0, vw, vh, 0.02, 0.04, 0.08, alpha, 0)
        ui.draw_text_px(vw / 2 - 330 * k, vh / 2 - 90 * k, I.t(s.title), 72 * k, 1, 1, 1, alpha, 2, 0)
        ui.draw_text_px(vw / 2 - 330 * k, vh / 2 + 20 * k, I.t(s.subtitle), 40 * k, 0.95, 0.75, 0.2, alpha, 2, 0)
        return
    end
    ui.draw_rect(0, 0, vw, 90 * k * slide, 0, 0, 0, 1, 0)
    ui.draw_rect(0, vh - 90 * k * slide, vw, 90 * k * slide, 0, 0, 0, 1, 0)
    local x = -700 * k * (1.0 - slide) + 80 * k
    ui.draw_rect(x, vh - 300 * k, 660 * k, 150 * k, 0.04, 0.07, 0.13, 0.9, 6 * k)
    ui.draw_rect(x, vh - 300 * k, 12 * k, 150 * k, 0.95, 0.75, 0.2, 1, 0)
    ui.draw_text_px(x + 40 * k, vh - 282 * k, I.t(s.title), 52 * k, 1, 1, 1, 1, 2, 0)
    ui.draw_text_px(x + 40 * k, vh - 208 * k, I.t(s.subtitle), 28 * k, 0.95, 0.75, 0.2, 1, 2, 0)
end

-- tira da frente o arremessador, a bola e os defensores da partida enquanto voce arremessa
local function go_pitch(me)
    cam.drop()
    relax()
    for _, p in ipairs(game.fielders) do
        pcall(remove, p.ped, "PED::DELETE_PED")
    end
    for _, p in ipairs(game.mates) do
        pcall(remove, p.ped, "PED::DELETE_PED")
    end
    pcall(remove, game.ped, "PED::DELETE_PED")
    pcall(remove, game.ball, "OBJECT::DELETE_OBJECT")
    game.ped, game.ball, game.fielder, game.fielder_asked = nil, nil, nil, nil
    game.fielders, game.mates = {}, {}
    game.t, game.windup, game.hit, game.fielding, game.run, game.pending = nil, nil, nil, nil, nil, nil
    game.pitch_due, game.pitching = false, { time = 0.0, ok = false }
    vise.events.emit("beisebol.sua_vez", {})
end

-- volta ao bastao: chama de novo o arremessador e a bola
local function back_to_bat(runs)
    local me = vise.native.call("PLAYER::PLAYER_PED_ID", "->h")
    game.pitching = nil
    game.asked, game.wait = 0.0, PAUSE + 1.0
    vise.native.call("VISE::_CREATE_PED", "u64,v3,f32->i32", PITCHER, game.x, game.y, game.z, math.atan2(game.fx, -game.fy) % (2 * math.pi))
    vise.native.call("VISE::_CREATE_OBJECT", "u64,v3,b->i32", BALL, game.x, game.y, game.z + 0.2, false)
    give_bat(me)
    stance(me)
    ready(me, 0.25)
    rival_done(runs)
    if not game.done then
        game.wait = 5.0
        game.next_batter, game.sad, game.enter = false, nil, true
        transition("SUA VEZ DE REBATER", "Adversario marcou " .. runs, 4.0, true, nil)
        show.swap = true
    end
end

local function new_match()
    game.match = { inning = 0, balls = 0, strikes = 0, outs = 0, home = 0, away = 0, line_away = {}, line_home = {},
        hits_home = 0, hits_away = 0, best = 0, pitches = 0, k = 0, ab = 0, h = 0, hr = 0, innings = game.innings or 3 }
    game.done, game.wait = false, PAUSE
    game.pitch_due = false
    hud:reset()
    if game.bat_first then
        game.match.inning, game.match.line_home[1] = 1, 0
        show_state()
    else
        next_inning()
    end
end

-- tres eliminados rebatendo
local function end_batting()
    local m = game.match
    if not game.bat_first then
        if m.inning >= m.innings and m.home ~= m.away then
            finish()
        else
            next_inning()
        end
    elseif m.inning >= m.innings and m.away > m.home then
        finish()
    else -- a parte de baixo da mesma entrada: voce arremessa
        m.balls, m.strikes, m.outs = 0, 0, 0
        m.line_away[m.inning] = 0
        game.pitch_due = true
        show_state()
    end
end

-- kind: ball, strike_looking, strike_swing, weak, hit, homerun
local function call_pitch(kind, data)
    local m = game.match
    if game.done then
        return
    end
    data = data or {}
    -- som: tacada quando o taco pega, luva quando a bola passa
    if kind ~= "weak" and kind ~= "hit" and kind ~= "homerun" then -- a tacada ja tocou no contato
        Som.play("sons_beisebol/luva.wav")
    end
    local over = false
    local function score(n)
        m.home += n
        m.line_home[m.inning] += n
    end
    if kind == "ball" then
        m.balls += 1
        if m.balls >= 4 then
            kind, over = "walk", true
            if game.hits == HITS_MARKED then -- no campo marcado a base por bolas poe um corredor na 1a
                game.walked, data.subtitle = true, "VAI PARA A 1ª BASE"
            else
                score(1)
            end
        end
    elseif kind == "strike_looking" or kind == "strike_swing" then
        m.strikes += 1
        if m.strikes >= 3 then
            kind, over = "strikeout", true
            m.outs += 1
            m.k += 1
            m.ab += 1
        end
    elseif kind == "weak" then
        over = true
        m.outs += 1
        m.ab += 1
    else
        over = true
        if game.hits == HITS_MARKED then -- o ponto so entra quando o corredor cruza o home
            if kind == "homerun" then
                data.runs = 1 + #game.mates
            else
                data.subtitle = "CORRIDA NAS BASES · " .. math.floor(data.distance or 26) .. " m"
            end
        else
            data.runs = if kind == "homerun" then 2 else 1
            score(data.runs)
        end
        m.hits_home += 1
        m.ab += 1
        m.h += 1
        m.hr += if kind == "homerun" then 1 else 0
        m.best = math.max(m.best, data.distance or 0)
    end
    if kind == "strikeout" then
        game.sad = 14
    elseif kind == "walk" then
        game.sad = 17
    end
    if over then
        m.balls, m.strikes = 0, 0
        game.next_batter = true -- a roupa troca quando a jogada terminar
    end
    data.third_out = m.outs >= 3 and kind ~= "strikeout"
    if kind == "homerun" then -- com tres nas bases sao 4 corridas: grand slam
        hud.art_banner = art.start(if data.runs == 4 then "grand-slam" else "homerun")
    end
    hud:popup(kind, data)
    show_state()
    vise.log(string.format("[beisebol] %s: %d x %d, eliminados %d", kind, m.home, m.away, m.outs))
    if not game.bat_first and m.inning >= m.innings and m.home > m.away then
        finish()
    elseif m.outs >= 3 then
        end_batting()
    end
end

local function start_game(me, x, y, z)
    -- na direcao para onde a camera olha
    local _, _, turn = vise.native.call("CAMERA::GET_GAMEPLAY_CAM_ROT", "i32->v3", 2)
    local fx, fy = -math.sin(turn), math.cos(turn)
    local px, py, pz = x + fx * DISTANCE, y + fy * DISTANCE, z - 0.9
    local flight, hits = FLIGHT, HITS_SMALL
    -- no campo marcado o arremessador fica no lugar marcado, para onde quer que a camera olhe
    if math.sqrt((field.x - HOME.x) ^ 2 + (field.y - HOME.y) ^ 2) < 1.0 then
        local dx, dy = MOUND.x - x, MOUND.y - y
        local d = math.sqrt(dx * dx + dy * dy)
        fx, fy = dx / d, dy / d
        px, py, pz = MOUND.x, MOUND.y, MOUND.z + 0.1
        flight, hits = MARKED_FLIGHT, HITS_MARKED
    end
    give_bat(me)
    game = { fx = fx, fy = fy, x = px, y = py, z = pz, ground = z - 1.0, batter = { x = x, y = y, z = z }, mates = {}, fielders = {}, mates_inning = 1,flight = flight, hits = hits, asked = 0.0, wait = PAUSE, t = nil, count = 0 }
    vise.native.call("VISE::_CREATE_PED", "u64,v3,f32->i32", PITCHER, game.x, game.y, game.z, math.atan2(fx, -fy) % (2 * math.pi))
    vise.native.call("VISE::_CREATE_OBJECT", "u64,v3,b->i32", BALL, game.x, game.y, game.z + 0.2, false)
    stance(me)
    ready(me, 0.25)
    new_match()
    game.menu = if flight == MARKED_FLIGHT then Menu.new() else nil
    Roupa.start()
    note("Aperte W, A, S ou D para sair do jogo.", 5)
    if flight == MARKED_FLIGHT then
        cam.start()
        cam.intro = cam.id ~= nil
        music.start()
        if cam.intro then -- enquanto a camera gira, o rebatedor se prepara (13)
            relax()
            anims.me(me, 13)
            game.back = 4.85 -- o clipe 13 dura 4,93 s; depois vai para a posicao de rebatida
        end
    end
end

local function find_pitcher(me)
    local out = buffer.create(16)
    if vise.native.call("PED::GET_CLOSEST_PED", "v3,f32,b,b,buf,b,b,b,b->b", game.x, game.y, game.z, 2.5, true, true, out, false, false, false, false) ~= true then
        return
    end
    local h = buffer.readstring(out, 0, 16)
    if h == me or not valid(h) or tostring(vise.native.call("ENTITY::GET_ENTITY_MODEL", "h->u64", h)):upper() ~= tostring(PITCHER):upper() then
        return
    end
    game.ped = h
    vise.native.call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true)
    vise.native.call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", h, true)
    vise.native.call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", h, true)
    -- quem o script cria nasce invisivel
    vise.native.call("ENTITY::RESET_ENTITY_ALPHA", "h->", h)
    vise.native.call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", h, true)
    pitcher_wait(h)
    vise.log(string.format("[beisebol] arremessador em %.1f %.1f %.1f", game.x, game.y, game.z))
end

local function find_ball()
    local h = vise.native.call("OBJECT::GET_CLOSEST_OBJECT_OF_TYPE", "v3,f32,u64,u64,b->h", game.x, game.y, game.z + 0.2, 3.0, BALL, 0, false)
    if not valid(h) then
        return
    end
    game.ball = h
    vise.native.call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true)
    vise.native.call("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", h, false, false, false)
    vise.native.call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", h, true)
    vise.native.call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", h, false)
end

-- anota os giros: rumo do corpo e direcao do quadril (pelas coxas), so quando pulam de um instante para o outro
local seen = { hip = nil, head = nil, clock = 0.0, count = 0 }
local function watch(me, dt)
    seen.clock += dt
    local lx, ly = vise.native.call("PED::GET_PED_BONE_COORDS", "h,u32,v3->v3", me, vise.joaat("SKEL_L_Thigh"), 0, 0, 0)
    local rx, ry = vise.native.call("PED::GET_PED_BONE_COORDS", "h,u32,v3->v3", me, vise.joaat("SKEL_R_Thigh"), 0, 0, 0)
    local hip = math.deg(math.atan2(ry - ly, rx - lx))
    local head = math.deg(vise.native.call("ENTITY::GET_ENTITY_HEADING", "h->f32", me))
    local function jump(a, b)
        return math.abs((a - b + 180) % 360 - 180)
    end
    if seen.hip and seen.count < 60 and (jump(hip, seen.hip) > 35 or jump(head, seen.head) > 15) then
        seen.count += 1
        vise.log(string.format("[giro] quadril %.0f>%.0f rumo %.0f>%.0f golpe=%s bola=%.2f passo=%.2f jogo=%.2f",
            seen.hip, hip, seen.head, head, tostring(game.back ~= nil), game.t or -1, dt, seen.clock))
    end
    seen.hip, seen.head = hip, head
end

-- corrida ate a 1a base. O jogo ignora ordem de andar no jogador, entao o script empurra os controles
-- 1a, 2a, 3a e home, como o Leo marcou (a 2a ainda vai ser calibrada)
-- quadrado certo a partir do home, 1a e 3a marcados (a 2a marcada estava 6 m curta)
local BASES = { { x = -3305.03, y = 4126.49 }, { x = -3307.08, y = 4168.29 }, { x = -3348.88, y = 4166.24 }, { x = -3346.83, y = 4124.44 } }
local NAMES = { "1a base", "2a base", "3a base", "home" }
local DECIDE = 4.0 -- segundos parado na base para apertar E

local function control(name, value)
    vise.native.call("PAD::SET_CONTROL_VALUE_NEXT_FRAME", "i32,u32,f32->b", 0, bit32.band(vise.joaat(name), 0xFFFFFFFF), value)
end

-- defensor: busca a bola e joga na base para onde o corredor vai -----------------
local REACT, WINDUP, THROW_SPEED = 0.8, 0.7, 20.0

local function move_ped(ped, x, y, z)
    vise.native.call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", ped, x, y, z, false, false, false, 0.0)
end

-- os sete defensores (sem receptor; o arremessador e o oitavo). a anda do home para a 1a base, b do home para a 3a
local SPOTS = {
    { 0.97, 0.07 }, -- 1a base
    { 0.93, 0.62 }, -- 2a base
    { 0.62, 0.93 }, -- interbase
    { 0.07, 0.97 }, -- 3a base
    { 0.45, 1.40 }, -- jardineiro esquerdo
    { 1.25, 1.25 }, -- jardineiro central
    { 1.40, 0.45 }, -- jardineiro direito
}
local function posts()
    local out = {}
    for i, s in ipairs(SPOTS) do
        local x = HOME.x + s[1] * (BASES[1].x - HOME.x) + s[2] * (BASES[3].x - HOME.x)
        local y = HOME.y + s[1] * (BASES[1].y - HOME.y) + s[2] * (BASES[3].y - HOME.y)
        out[i] = { x, y, HOME.z + 0.4 }
    end
    return out
end

-- manda um defensor ate um ponto; se a ordem do jogo nao andar, o script leva
local function go_to(m, tx, ty, dt)
    local x, y, z = vise.native.call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", m.ped, true)
    local dx, dy = tx - x, ty - y
    local d = math.sqrt(dx * dx + dy * dy)
    if d < 1.5 then
        m.sent, m.push = nil, nil
        return
    end
    if m.sent == nil or math.abs(m.sent[1] - tx) + math.abs(m.sent[2] - ty) > 1.0 then
        m.sent, m.from, m.clock, m.push = { tx, ty }, { x, y }, 0.0, nil
        vise.native.call("TASK::TASK_GO_TO_COORD_ANY_MEANS", "h,v3,f32,h,b,u32,f32->", m.ped, tx, ty, game.ground, 3.0, NONE, false, 0, -1.0)
        pcall(vise.native.call, "PED::FORCE_PED_MOTION_STATE", "h,u32,b,i32,b->b", m.ped, vise.joaat("motionstate_sprint"), false, 0, false)
    end
    m.clock += dt
    if m.clock > 1.5 and not m.push and math.sqrt((x - m.from[1]) ^ 2 + (y - m.from[2]) ^ 2) < 0.5 then
        m.push = true
    end
    if m.push then
        local step = math.min(6.0 * dt, d)
        vise.native.call("ENTITY::SET_ENTITY_HEADING", "h,f32->", m.ped, math.atan2(-dx, dy) % (2 * math.pi))
        move_ped(m.ped, x + dx / d * step, y + dy / d * step, z)
        pcall(vise.native.call, "PED::FORCE_PED_MOTION_STATE", "h,u32,b,i32,b->b", m.ped, vise.joaat("motionstate_sprint"), false, 0, false)
    end
end

-- quem busca: o mais perto da bola (so troca se outro estiver 5 m mais perto)
local function choose(f, b)
    local best, best_d, now_d = nil, math.huge, math.huge
    for _, m in ipairs(game.fielders) do
        if valid(m.ped) and not m.stays then
            local x, y = vise.native.call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", m.ped, true)
            local d = math.sqrt((b.x - x) ^ 2 + (b.y - y) ^ 2)
            if m.ped == game.fielder then
                now_d = d
            end
            if d < best_d then
                best, best_d = m, d
            end
        end
    end
    if best and best.ped ~= game.fielder and (not f.chosen or best_d < now_d - 5.0) then
        vise.native.call("TASK::CLEAR_PED_TASKS", "h,b->", best.ped, false)
        if valid(game.fielder) then -- o anterior para de correr
            vise.native.call("TASK::CLEAR_PED_TASKS", "h,b->", game.fielder, false)
        end
        game.fielder = best.ped
        best.sent, best.push = nil, nil
        f.push, f.last, f.to_run, f.order = nil, nil, nil, 0.0
    end
    f.chosen = true
end

-- os outros cobrem a base para onde o corredor vai e a seguinte
local function cover(dt)
    local target = game.run and game.run.target or 1
    local wanted = { target, math.min(target + 1, 4) }
    if target == 4 then
        wanted = { 4, 1 }
    end
    local busy = {}
    for _, n in ipairs(wanted) do
        local best, best_d = nil, math.huge
        for _, m in ipairs(game.fielders) do
            if valid(m.ped) and m.ped ~= game.fielder and not busy[m] and not m.stays then
                local x, y = vise.native.call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", m.ped, true)
                local d = math.sqrt((BASES[n].x - x) ^ 2 + (BASES[n].y - y) ^ 2)
                if d < best_d then
                    best, best_d = m, d
                end
            end
        end
        if best and best_d < 20.0 then -- so quem ja esta perto da base vai cobrir
            busy[best] = true
            go_to(best, BASES[n].x, BASES[n].y, dt)
        end
    end
    -- ajuda na bola quem esta a menos de 18 m dela; os outros ficam parados no lugar
    local b = game.hit
    for _, m in ipairs(game.fielders) do
        if valid(m.ped) and m.ped ~= game.fielder and not busy[m] and not m.stays then
            local x, y = vise.native.call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", m.ped, true)
            if b and not b.held and math.sqrt((b.x - x) ^ 2 + (b.y - y) ^ 2) < 18.0 then
                go_to(m, b.x, b.y, dt)
            elseif m.sent then
                vise.native.call("TASK::CLEAR_PED_TASKS", "h,b->", m.ped, false)
                m.sent, m.push = nil, nil
            end
        end
    end
end

-- quem nao esta correndo fica na postura: receptor agachado (2), os outros parados (8)
local function poses()
    for i, m in ipairs(game.fielders) do
        if valid(m.ped) then
            if i == 8 then
                local at = posts()[i]
                local _, _, z = vise.native.call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", m.ped, true)
                if not m.stays or math.abs(z - game.batter.z) > 0.15 then
                    m.stays = true
                    move_ped(m.ped, at[1], at[2], game.batter.z)
                    vise.native.call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", m.ped, true)
                    vise.log(string.format("[defesa] receptor estava em z %.2f, chao do Jason %.2f", z, game.batter.z))
                end
            end
            local moving = m.sent ~= nil or (game.fielding ~= nil and m.ped == game.fielder) or (m.busy or 0.0) > vise.time.clock()
            local want = not moving and (if i == 8 then 2 else 15) or nil -- 15: maos nos joelhos
            if m.pose ~= want then
                if m.pose then
                    anims.stop(m.ped, m.pose)
                end
                if want then
                    anims.play(m.ped, want, true)
                end
                m.pose = want
            end
        end
    end
end

-- home run: o arremessador e os jardineiros se abatem (19)
local function mourn()
    if valid(game.ped) then
        game.rest = 6.5 -- o clipe 19 dura 6,6 s: volta a esperar antes de ele acabar
        anims.play(game.ped, 19)
    end
    for _, i in ipairs({ 5, 6, 7 }) do
        local m = game.fielders[i]
        if m and valid(m.ped) then
            if m.pose then
                anims.stop(m.ped, m.pose)
                m.pose = nil
            end
            m.busy = vise.time.clock() + 5.0
            anims.play(m.ped, 19)
        end
    end
end

-- encerra a jogada: salvo ou eliminado
local function settle(safe, base)
    local f = game.fielding
    if f == nil then
        return
    end
    game.fielding = nil
    if game.hit then
        game.hit.held, game.hit.done = true, true
    end
    if game.run then
        game.run.wait, game.run.back, game.run.out, game.run.slide = nil, 2.0, not safe, nil
    end
    call_pitch(if safe then "hit" else "weak", f.data)
    note(string.format(if safe then "SALVO na %s!" else "ELIMINADO na %s!", NAMES[base]), 4)
    vise.log(string.format("[defesa] %s na %s aos %.1f s", if safe then "salvo" else "eliminado", NAMES[base], f.clock))
    for i, m in ipairs(game.fielders) do
        if valid(m.ped) then
            local at = posts()[i]
            vise.native.call("TASK::CLEAR_PED_TASKS", "h,b->", m.ped, false)
            move_ped(m.ped, at[1], at[2], at[3])
            m.sent, m.push, m.pose, m.busy = nil, nil, nil, nil
        end
    end
    if safe then -- o jardineiro lamenta (20)
        local chaser = nil
        for _, m in ipairs(game.fielders) do
            if m.ped == game.fielder and valid(m.ped) then
                chaser = m
            end
        end
        if chaser then
            chaser.busy = vise.time.clock() + 2.9
            anims.play(chaser.ped, 20)
        end
    elseif valid(game.ped) then -- o arremessador comemora (25)
        game.rest = 4.85 -- o clipe 25 dura 4,93 s
        anims.play(game.ped, 25)
    end
end

local function find_fielder(me)
    local i = #game.fielders + 1
    local at = posts()[i]
    local px, py, pz = at[1], at[2], at[3]
    if game.fielder_asked ~= i then
        game.fielder_asked = i
        vise.native.call("VISE::_CREATE_PED", "u64,v3,f32->i32", PITCHER, px, py, pz, 0.0)
        return
    end
    local out = buffer.create(16)
    if vise.native.call("PED::GET_CLOSEST_PED", "v3,f32,b,b,buf,b,b,b,b->b", px, py, pz, 4.0, true, true, out, false, false, false, false) ~= true then
        return
    end
    local h = buffer.readstring(out, 0, 16)
    if h == me or h == game.ped or not valid(h) or tostring(vise.native.call("ENTITY::GET_ENTITY_MODEL", "h->u64", h)):upper() ~= tostring(PITCHER):upper() then
        return
    end
    for _, m in ipairs(game.fielders) do
        if m.ped == h then
            return
        end
    end
    table.insert(game.fielders, { ped = h })
    game.fielder = game.fielder or h
    vise.native.call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true)
    vise.native.call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", h, true)
    vise.native.call("ENTITY::RESET_ENTITY_ALPHA", "h->", h)
    vise.native.call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", h, true)
    vise.log("[defesa] defensor " .. i .. " em campo")
end

local function defend(dt, me)
    if game.hits ~= HITS_MARKED then
        return
    end
    if #game.fielders < #SPOTS then
        find_fielder(me)
    end
    poses()
    local f, b = game.fielding, game.hit
    if f == nil or b == nil or not valid(game.fielder) then
        return
    end
    f.clock += dt
    if f.phase == "chase" and f.clock >= REACT then
        choose(f, b)
    end
    cover(dt)
    local x, y, z = vise.native.call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", game.fielder, true)
    if f.clock > 20.0 then
        settle(true, game.run and game.run.target or 1)
    elseif f.phase == "chase" then
        if f.clock < REACT then
            return
        end
        local dx, dy = b.x - x, b.y - y
        local d = math.sqrt(dx * dx + dy * dy)
        if d < 1.3 and b.landed and b.z < b.ground + 1.8 then
            f.phase, f.t, b.held = "hold", 0.0, true
            vise.native.call("TASK::CLEAR_PED_TASKS", "h,b->", game.fielder, false)
            vise.log(string.format("[defesa] pegou a bola aos %.1f s", f.clock))
            return
        end
        f.order -= dt
        if f.order <= 0 then
            -- se a ordem de correr nao andar, o script leva o defensor
            if f.last and not f.push and math.sqrt((x - f.last[1]) ^ 2 + (y - f.last[2]) ^ 2) < 0.5 then
                f.push = true
                vise.log("[defesa] ordem ignorada, movendo pelo script")
            end
            f.order, f.last = 1.5, { x, y }
            -- nova ordem so se a bola saiu de perto do destino, para a corrida nao recomecar
            if not f.push and (f.to_run == nil or math.sqrt((b.x - f.to_run[1]) ^ 2 + (b.y - f.to_run[2]) ^ 2) > 2.0) then
                f.to_run = { b.x, b.y }
                -- o mesmo comando que o mod de tenis usa para o adversario correr
                vise.native.call("TASK::TASK_GO_TO_COORD_ANY_MEANS", "h,v3,f32,h,b,u32,f32->", game.fielder, b.x, b.y, b.ground, 3.0, NONE, false, 0, -1.0)
                pcall(vise.native.call, "PED::FORCE_PED_MOTION_STATE", "h,u32,b,i32,b->b", game.fielder, vise.joaat("motionstate_sprint"), false, 0, false)
            end
        end
        if f.push and d > 0.01 then
            local step = math.min(6.0 * dt, d)
            vise.native.call("ENTITY::SET_ENTITY_HEADING", "h,f32->", game.fielder, math.atan2(-dx, dy) % (2 * math.pi))
            move_ped(game.fielder, x + dx / d * step, y + dy / d * step, z)
            pcall(vise.native.call, "PED::FORCE_PED_MOTION_STATE", "h,u32,b,i32,b->b", game.fielder, vise.joaat("motionstate_sprint"), false, 0, false)
        end
    elseif f.phase == "hold" then
        b.x, b.y, b.z = vise.native.call("PED::GET_PED_BONE_COORDS", "h,u32,v3->v3", game.fielder, vise.joaat("SKEL_R_Hand"), 0.08, 0, 0)
        f.t += dt
        if f.t >= WINDUP then
            local base = game.run and game.run.target or 1
            local to = BASES[base]
            local dist = math.sqrt((to.x - b.x) ^ 2 + (to.y - b.y) ^ 2)
            f.phase, f.t, f.base = "throw", 0.0, base
            anims.play(game.fielder, 9) -- o gesto de lancar
            for _, m in ipairs(game.fielders) do
                if m.ped == game.fielder then
                    m.busy, m.pose = vise.time.clock() + 3.0, nil
                end
            end
            f.from, f.to = { b.x, b.y, b.z }, { to.x, to.y, game.ground + 1.2 }
            f.time = math.max(dist / THROW_SPEED, 0.3)
            vise.log(string.format("[defesa] jogou para a %s, %.0f m", NAMES[base], dist))
        end
    else
        f.t += dt
        local s = math.min(f.t / f.time, 1.0)
        local px, py, pz = b.x, b.y, b.z
        b.x = f.from[1] + (f.to[1] - f.from[1]) * s
        b.y = f.from[2] + (f.to[2] - f.from[2]) * s
        b.z = f.from[3] + (f.to[3] - f.from[3]) * s + 2.0 * s * (1.0 - s)
        Debug.line({ px, py, pz }, { b.x, b.y, b.z }, { color = "cyan", thickness = 2, seconds = 0.8 })
        if s >= 1.0 then
            local r = game.run
            if r == nil or r.wait then -- o corredor ja esta parado numa base
                settle(true, r and r.target or f.base)
            elseif r.target == f.base then
                settle(false, f.base)
            else -- ele passou para outra base: a bola vai atras
                f.phase, f.t = "hold", WINDUP
            end
        end
    end
end

-- companheiros: quem ficou salvo numa base continua la, e o Jason volta a rebater --------
local MATE = vise.mm3_64("a_f_x_aa_activeweartennis_sport_mixed_mid_00")

local function drop_mate(i)
    pcall(remove, game.mates[i].ped, "PED::DELETE_PED")
    table.remove(game.mates, i)
end

-- poe um companheiro na base onde o Jason parou; quem estava na frente avanca
local function leave_mate(base)
    local taken = base
    table.sort(game.mates, function(a, b) return a.to < b.to end)
    for _, m in ipairs(game.mates) do
        if m.to <= taken then
            m.to = taken + 1
        end
        taken = m.to
    end
    table.insert(game.mates, { base = base, to = base, ped = nil, asked = false })
end

local function advance_mates(homerun)
    for _, m in ipairs(game.mates) do
        m.to = if homerun then 4 else math.min(m.to + 1, 4)
    end
end

local function mates(dt, me)
    if game.match.inning ~= game.mates_inning then -- trocou a entrada: bases vazias
        if #game.mates > 0 then
            note("3 eliminados: trocou o lado e as bases ficam vazias.", 6)
        end
        while #game.mates > 0 do
            drop_mate(1)
        end
        game.mates_inning = game.match.inning
    end
    if game.walked then
        game.walked = false
        leave_mate(1)
    end
    for i = #game.mates, 1, -1 do
        local m = game.mates[i]
        local nxt = math.min(m.base + 1, m.to) -- uma base de cada vez, sem cortar o campo
        local goal = BASES[nxt]
        if not valid(m.ped) then
            local at = BASES[m.base]
            if not m.asked then
                m.asked = true
                vise.native.call("VISE::_CREATE_PED", "u64,v3,f32->i32", MATE, at.x, at.y, game.ground + 1.0, 0.0)
            else
                local out = buffer.create(16)
                if vise.native.call("PED::GET_CLOSEST_PED", "v3,f32,b,b,buf,b,b,b,b->b", at.x, at.y, game.ground + 1.0, 4.0, true, true, out, false, false, false, false) == true then
                    local h = buffer.readstring(out, 0, 16)
                    local taken = false -- nao pegar um companheiro que ja e outro corredor
                    for _, other in ipairs(game.mates) do
                        taken = taken or other.ped == h
                    end
                    if not taken and h ~= me and valid(h) and tostring(vise.native.call("ENTITY::GET_ENTITY_MODEL", "h->u64", h)):upper() == tostring(MATE):upper() then
                        m.ped = h
                        vise.native.call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true)
                        vise.native.call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", h, true)
                        vise.native.call("ENTITY::RESET_ENTITY_ALPHA", "h->", h)
                        vise.native.call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", h, true)
                    end
                end
            end
        else
            local x, y, z = vise.native.call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", m.ped, true)
            local dx, dy = goal.x - x, goal.y - y
            local d = math.sqrt(dx * dx + dy * dy)
            local resting = m.base == m.to -- parado na base (6)
            if resting ~= m.resting then
                m.resting = resting
                if resting then
                    anims.play(m.ped, 6, true)
                else
                    anims.stop(m.ped, 6)
                end
            end
            if d < (if nxt == 4 then 2.5 else 1.5) then
                m.base, m.sent, m.push, m.clock = nxt, nil, nil, nil
                if nxt == 4 then
                    drop_mate(i)
                    score_run()
                end
            else
                if m.sent ~= nxt then
                    m.sent, m.clock, m.from, m.push = nxt, 0.0, { x, y }, nil
                    vise.native.call("TASK::TASK_GO_TO_COORD_ANY_MEANS", "h,v3,f32,h,b,u32,f32->", m.ped, goal.x, goal.y, game.ground, 3.0, NONE, false, 0, -1.0)
                    pcall(vise.native.call, "PED::FORCE_PED_MOTION_STATE", "h,u32,b,i32,b->b", m.ped, vise.joaat("motionstate_sprint"), false, 0, false)
                end
                m.clock += dt
                if m.clock > 1.5 and not m.push and math.sqrt((x - m.from[1]) ^ 2 + (y - m.from[2]) ^ 2) < 0.5 then
                    m.push = true
                end
                if m.push then -- a ordem nao andou: o script leva
                    local step = math.min(6.0 * dt, d)
                    vise.native.call("ENTITY::SET_ENTITY_HEADING", "h,f32->", m.ped, math.atan2(-dx, dy) % (2 * math.pi))
                    vise.native.call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", m.ped, x + dx / d * step, y + dy / d * step, z, false, false, false, 0.0)
                    pcall(vise.native.call, "PED::FORCE_PED_MOTION_STATE", "h,u32,b,i32,b->b", m.ped, vise.joaat("motionstate_sprint"), false, 0, false)
                end
            end
        end
    end
end

-- true enquanto o batedor esta correndo ou voltando
local function baserun(dt, me, x, y)
    local r = game.run
    if r == nil then
        return false
    end
    if r.delay > 0 then -- deixa o golpe terminar
        r.delay -= dt
        if r.delay <= 0 and cam.id ~= nil and not cam.wide then
            r.delay = 0.001 -- no home run ele so corre depois que a camera voltar
        end
        if r.delay <= 0 then
            relax()
            vise.native.call("WEAPON::SET_CURRENT_PED_WEAPON", "h,u32,b,i32,b,b,i32->", me, UNARMED, true, 0, false, false, 0)
        end
        return true
    end
    -- as teclas da corrida nao podem fazer outra coisa no jogo
    for _, name in ipairs({ "INPUT_CONTEXT", "INPUT_COVER" }) do
        pcall(vise.native.call, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, vise.joaat(name), false)
    end
    local go, come = vise.input.just_pressed("E") == true or pad("RB"), vise.input.just_pressed("Q") == true or pad("LB")
    if r.wait then -- parado na base: E avanca; sem tecla, a jogada acaba
        r.wait -= dt
        if go then
            anims.clear(me)
            r.target, r.wait, r.time, r.returning =r.target + 1, nil, 0.0, false
            note("Correndo para a " .. NAMES[r.target] .. "... (Q volta)", 3)
        elseif r.wait <= 0 and game.fielding == nil then
            r.wait, r.back = nil, 0.5
        end
        return true
    end
    if r.back == nil then
        if not r.auto then
            if come and not r.returning and r.target > 1 then
                r.target, r.returning, r.queued, r.time = r.target - 1, true, false, 0.0
                note("Voltando para a " .. NAMES[r.target] .. "...", 3)
            elseif go and r.returning then
                r.target, r.returning, r.time = r.target + 1, false, 0.0
                note("Seguindo para a " .. NAMES[r.target] .. "...", 3)
            elseif go and r.target < 4 then
                r.queued = true
                note("Vai passar direto pela " .. NAMES[r.target] .. ".", 2)
            end
        end
        r.time += dt
        local goal = BASES[r.target]
        local dx, dy = goal.x - x, goal.y - y
        local d = math.sqrt(dx * dx + dy * dy)
        if r.time > 15.0 then
            settle(true, r.target)
            r.back, r.out = 1.0, true -- nao chegou a base: nao fica companheiro
            note("Corrida interrompida.", 3)
            return true
        end
        -- chegada apertada (o defensor ja esta com a bola): desliza (21) nos ultimos metros
        if not r.slide and r.slid ~= r.target and not r.auto and not r.queued and not r.returning
            and game.fielding and game.fielding.phase ~= "chase" and d > 1.5 and d < 4.5 then
            r.slide, r.slid = 0.0, r.target
            anims.me(me, 21)
            vise.log(string.format("[beisebol] deslize a %.1f m", d))
        end
        if r.slide then
            r.slide += dt
            if r.slide < 0.75 and d > 0.3 then
                local step = math.min(d, d * dt / math.max(0.75 - r.slide, dt))
                local _, _, z = vise.native.call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", me, true)
                move_ped(me, x + dx / d * step, y + dy / d * step, z)
                r.mx = nil
                return true
            end
            r.slide = nil
        end
        if d < 1.5 then
            vise.log(string.format("[beisebol] chegou: %s em %.1f s", NAMES[r.target], r.time))
            r.time = 0.0
            if r.target == 4 then
                settle(true, 4)
                r.back = 2.0
                score_run()
            elseif r.auto or r.queued then
                r.target, r.queued, r.returning = r.target + 1, false, false
            elseif r.returning then
                r.returning, r.wait = false, DECIDE
                note("De volta na " .. NAMES[r.target] .. ". E avanca.", 4)
            else
                r.wait = DECIDE
                note("SALVO na " .. NAMES[r.target] .. "! E avanca para a " .. NAMES[r.target + 1] .. ".", 4)
            end
            return true
        end
        dx, dy = dx / d, dy / d
        local _, _, turn = vise.native.call("CAMERA::GET_GAMEPLAY_CAM_ROT", "i32->v3", 2)
        r.dir = { dx, dy }
        if cam.id ~= nil and cam.yaw then
            turn = cam.yaw -- com camera do mod, o direcional segue ela
        end
        if r.view ~= cam.id then
            r.view, r.bias, r.mx = cam.id, 0.0, nil
        end
        -- mede para onde ele foi de fato e corrige o desvio
        if r.mx == nil then
            r.mx, r.my, r.mt = x, y, 0.0
        else
            r.mt += dt
            if r.mt >= 0.2 then
                local mx, my = x - r.mx, y - r.my
                if mx * mx + my * my > 0.25 then
                    local err = math.atan2(dy, dx) - math.atan2(my, mx)
                    err = (err + math.pi) % (2.0 * math.pi) - math.pi
                    r.bias = ((r.bias or 0.0) + 0.6 * err + math.pi) % (2.0 * math.pi) - math.pi
                end
                r.mx, r.my, r.mt = x, y, 0.0
            end
        end
        local c, s = math.cos(r.bias or 0.0), math.sin(r.bias or 0.0)
        local wx, wy = dx * c - dy * s, dx * s + dy * c
        local fx, fy = -math.sin(turn), math.cos(turn)
        control("INPUT_MOVE_UD", -(wx * fx + wy * fy))
        control("INPUT_MOVE_LR", wx * fy - wy * fx)
        control("INPUT_SPRINT", 1.0)
        return true
    end
    if not r.acted then -- no home comemora (26); eliminado na base, se abate (19)
        r.acted = true
        local n = if r.out then 19 elseif r.target == 4 then 26 else nil
        if n then
            anims.me(me, n)
            r.back = if n == 26 then 4.35 else 4.5 -- o clipe 26 dura 4,4 s
        end
    end
    r.back -= dt
    if r.back <= 0 then -- volta ao home para o proximo arremesso
        anims.clear(me)
        vise.native.call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", me, game.batter.x, game.batter.y, game.batter.z, false, false, false, 0.0)
        if not r.out and r.target < 4 then
            leave_mate(r.target)
        end
        game.run, game.wait = nil, PAUSE
        stance(me)
        give_bat(me)
        ready(me, 0.2)
    end
    return true
end

-- mapinha: cada um em coordenadas do campo (a = rumo a 1a base, b = rumo a 3a; 1 = uma base)
local function minimap(me)
    local e1x, e1y = BASES[1].x - HOME.x, BASES[1].y - HOME.y
    local e3x, e3y = BASES[3].x - HOME.x, BASES[3].y - HOME.y
    local det = e1x * e3y - e1y * e3x
    local dots = {}
    local function add(x, y, kind)
        local dx, dy = x - HOME.x, y - HOME.y
        table.insert(dots, { (dx * e3y - dy * e3x) / det, (e1x * dy - e1y * dx) / det, kind })
    end
    local function ped(h, kind)
        if valid(h) then
            local x, y = vise.native.call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
            add(x, y, kind)
        end
    end
    ped(game.ped, "foe")
    for _, m in ipairs(game.fielders) do
        ped(m.ped, "foe")
    end
    for _, m in ipairs(game.mates) do
        ped(m.ped, "runner")
    end
    ped(me, "me")
    if cam.id ~= nil and cam.wide and not cam.cine then
        local team = { me }
        for _, m in ipairs(game.mates) do
            table.insert(team, m.ped)
        end
        for _, h in ipairs(team) do
            if valid(h) then
                local x, y, z = vise.native.call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
                for i = 0, 15 do
                    local a, c = i / 16 * 2.0 * math.pi, (i + 1) / 16 * 2.0 * math.pi
                    Debug.line({ x + math.cos(a) * 0.9, y + math.sin(a) * 0.9, z - 0.95 }, { x + math.cos(c) * 0.9, y + math.sin(c) * 0.9, z - 0.95 },
                        { color = "yellow", thickness = 4 })
                end
            end
        end
    end
    if game.hit and not game.hit.done then
        add(game.hit.x, game.hit.y, "ball")
    end
    hud:map(dots)
    local on = {}
    for _, m in ipairs(game.mates) do
        on[m.base] = true
    end
    hud.on = on -- losango do placar
end

local function play(dt, me, x, y, z)
    if game.run == nil and math.sqrt((x - field.x) ^ 2 + (y - field.y) ^ 2) > 8.0 then
        stop_game("Jogo encerrado.")
        return
    end
    for _, key in ipairs({ "W", "A", "S", "D" }) do
        if vise.input.just_pressed(key) == true then
            stop_game("Jogo encerrado.")
            return
        end
    end
    -- no controle: segurar o circulo sai do jogo
    game.quit = if pad_held("B") then (game.quit or 0.0) + dt else 0.0
    if game.quit > 1.5 then
        stop_game("Jogo encerrado.")
        return
    end
    pcall(watch, me, dt)
    hud:update(dt)
    local running = baserun(dt, me, x, y)
    defend(dt, me)
    mates(dt, me)
    minimap(me)
    -- a comemoracao/lamento do rebatedor passa antes; so depois a tela fecha e ele troca
    if game.next_batter and game.run == nil and game.fielding == nil and game.t == nil and game.sad == nil and game.back == nil
        and show == nil and not game.done and not hud:busy() then
        game.next_batter = false
        if not game.pitch_due then -- na troca de lado a troca fica para a volta ao bastao
            game.enter = true
            transition("PROXIMO REBATEDOR", "Rebatedor " .. (game.match.ab + 1), 2.6, true, nil)
            show.swap = true
        end
    end
    if game.hits == HITS_MARKED and cam.id == nil and show == nil and not game.done and game.run == nil and game.fielding == nil and game.pending == nil
        and (game.hit == nil or game.hit.done) then
        cam.start()
        cam.bat = cam.id ~= nil
    end
    -- cena entre um rebatedor e outro: strike out (14), base por bolas (17) e o proximo entrando (11)
    if game.run == nil and game.t == nil and game.fielding == nil and show == nil and not Roupa.busy() and not cam.busy() and not game.done then
        local n, seconds = nil, 0.0
        if game.sad then
            n, seconds, game.sad = game.sad, if game.sad == 14 then 4.4 else 3.9, nil
        elseif game.enter then
            n, seconds, game.enter = 11, 3.7, false
        end
        if n then
            relax()
            anims.me(me, n)
            game.back, game.wait = seconds, math.max(game.wait, seconds + 0.3)
        end
    end
    if game.done and (vise.input.just_pressed("ENTER") == true or pad("A")) then
        if game.hits == HITS_MARKED then
            game.menu = Menu.new()
        else
            new_match()
        end
    end
    -- sem ataque do jogo durante a partida, para o Jason nao jogar o taco longe
    for _, name in ipairs({ "INPUT_ATTACK", "INPUT_ATTACK2", "INPUT_AIM", "INPUT_MELEE_ATTACK", "INPUT_MELEE_ATTACK_LIGHT", "INPUT_MELEE_ATTACK_HEAVY",
        "INPUT_JUMP", "INPUT_THROW_GRENADE", "INPUT_DROP_WEAPON", "INPUT_WEAPON_SPECIAL", "INPUT_WEAPON_SPECIAL_TWO", "INPUT_SELECT_WEAPON" }) do
        pcall(vise.native.call, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, vise.joaat(name), false)
    end
    if game.back then -- depois do golpe, volta para a posicao
        game.back -= dt
        if game.back <= 0.0 then
            game.back = nil
            anims.clear(me)
            ready(me, 0.1)
        end
    end
    if game.ped == nil or game.ball == nil then
        game.asked += dt
        if game.ped == nil then
            find_pitcher(me)
        end
        if game.ball == nil then
            find_ball()
        end
        if game.asked > 10.0 then
            vise.log("[beisebol] faltou: arremessador=" .. tostring(game.ped ~= nil) .. " bola=" .. tostring(game.ball ~= nil))
            stop_game("Nao consegui chamar o arremessador ou a bola.")
        end
        return
    end
    if game.rest then -- fim do arremesso: o arremessador volta a esperar
        game.rest -= dt
        if game.rest <= 0.0 then
            game.rest = nil
            pitcher_wait(game.ped)
        end
    end
    if game.t == nil then
        if game.windup == nil then
            game.wait -= dt
            if game.wait <= 0.0 and not game.done and not running and not game.next_batter and not Roupa.busy() and not cam.busy() and not hud:busy() then
                local m = game.match
                if m.balls == 0 and m.strikes == 0 then
                    hud:cards({ today = m.h .. "-" .. m.ab .. (if m.hr > 0 then " · " .. m.hr .. " HR" else "") },
                        { pitches = m.pitches, k = m.k })
                end
                m.pitches += 1
                stance(me)
                game.back = nil
                ready(me, 0.2)
                give_bat(me)
                pitcher_throw(game.ped)
                game.windup, game.rest = RELEASE, THROW - 0.1
                game.count += 1
                vise.native.call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", game.ball, true)
                vise.log("[beisebol] arremesso " .. game.count)
            end
            return
        end
        -- a bola fica na mao direita dele ate a hora de soltar
        local hx, hy, hz = vise.native.call("PED::GET_PED_BONE_COORDS", "h,u32,v3->v3", game.ped, vise.joaat("SKEL_R_Hand"), 0.08, 0, 0)
        vise.native.call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", game.ball, hx, hy, hz, false, false, false, 0.0)
        game.windup -= dt
        if game.windup <= 0.0 then
            game.windup = nil
            local ax, ay = stance(me)
            game.from = { hx, hy, hz }
            game.zone = math.random() < 0.65 -- fora da zona a bola passa longe e alta
            -- na zona, a bola passa onde o taco passa; fora, mais longe e mais alta
            local front, up = HIT_FRONT + (if game.zone then 0.0 else 0.9), HIT_UP + (if game.zone then 0.0 else 0.7)
            game.to = { x + ax * front + ay * HIT_RIGHT, y + ay * front - ax * HIT_RIGHT, z + up }
            game.speed, game.sped, game.timing = math.random(128, 152), false, nil
            hud:hide_cards()
            game.t = 0.0
            game.hit, game.swung, game.pending = nil, false, nil
        end
        return
    end
    -- o taco pego no menu durante o jogo ja fica guardado
    local now = vise.native.call("WEAPON::GET_SELECTED_PED_WEAPON", "h->u32", me)
    if now ~= nil and now ~= 0 and now ~= UNARMED and now ~= bat then
        bat = now
        vise.storage.set("beisebol_taco", bat)
        vise.log(string.format("[beisebol] taco 0x%08X", bat))
    end
    local pressed = swing_pressed()
    if pressed then
        vise.log(string.format("[beisebol] clique (%s) em t=%.2f", pressed, game.t or -1))
    end

    local hit = game.hit
    if hit == nil then
        game.t += dt / game.flight
    elseif not hit.held then
        fly(hit, dt)
    end
    local bx, by, bz
    if hit == nil then
        local t, a, b = game.t, game.from, game.to
        bx = a[1] + (b[1] - a[1]) * t
        by = a[2] + (b[2] - a[2]) * t
        bz = a[3] + (b[3] - a[3]) * t + 3.2 * t * (1.0 - t)
    else
        bx, by, bz = hit.x, hit.y, hit.z
    end
    vise.native.call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", game.ball, bx, by, bz, false, false, false, 0.0)

    -- rebatida: clique na hora em que a bola chega (t = 1)
    if hit == nil and not game.swung and pressed then
        game.swung = true
        swing(me)
        game.contact = { since = 0.0, gap = 99.0, at = 0.0, along = 0.0, high = 0.0 }
        game.back = (64 / 30) / SWING_RATE + 0.1
        local off = (game.t - 1.0) * game.flight + CONTACT -- segundos; negativo = cedo
        -- a que distancia (m) a bola esta do ponto do taco quando ele chega la
        local a, b = game.from, game.to
        local metres = math.abs(off) * math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2) / game.flight
        game.timing = math.clamp(off / 0.12, -1, 1)
        local word, kind
        -- home run e raro: precisa ser quase perfeito e ainda assim so 1 em cada 3 sai do campo
        if metres <= 0.15 and math.random() < 0.2 then
            word, kind = "PERFEITA!", "homerun"
        elseif metres <= 0.75 then
            word, kind = "Boa!", "hit"
        elseif metres <= 1.0 then
            word, kind = "Fraca", "weak"
        end
        -- fora da zona a bola passa a mais de 1 m de onde o taco cruza: nao ha como acertar
        if not game.zone then
            word = nil
        end
        if word == nil then
        else
            local far, angle = table.unpack(game.hits[kind])
            far *= 0.92 + math.random() * 0.16
            local side = math.clamp(off * 14.0, -1.1, 1.1) -- cedo puxa para um lado, tarde para o outro
            if math.abs(side) > math.pi / 4 then
                kind, word = "foul", "Falta" -- passou das linhas, que ficam a 45 graus
            end
            local dx = game.fx * math.cos(side) - game.fy * math.sin(side)
            local dy = game.fx * math.sin(side) + game.fy * math.cos(side)
            -- a bola so sai quando o taco chega nela
            game.pending = { left = CONTACT, angle = angle, dx = dx, dy = dy, far = far, timing = game.timing,
                kind = kind }
        end
        vise.log(string.format("[beisebol] rebatida %.2f s, %.0f cm, %s%s", off, metres * 100, word or "errou", if game.zone then "" else " (fora da zona)"))
    end

    -- registro do contato: a menor distancia entre a bola e o taco durante o golpe
    local c = game.contact
    if c then
        c.since += dt
        -- onde estao a mao, as duas pontas do taco e a bola, a partir do Jason (direita, frente, altura)
        local h = vise.native.call("ENTITY::GET_ENTITY_HEADING", "h->f32", me)
        local function rel(px, py, pz)
            local dx, dy = px - x, py - y
            return string.format("%.2f %.2f %.2f", dx * math.cos(h) + dy * math.sin(h), -dx * math.sin(h) + dy * math.cos(h), pz - z)
        end
        local function bone(t)
            return vise.native.call("PED::GET_PED_BONE_COORDS", "h,u32,v3->v3", me, vise.joaat("SKEL_R_Hand"),
                BAT_ORIGIN[1] + BAT_AXIS[1] * t, BAT_ORIGIN[2] + BAT_AXIS[2] * t, BAT_ORIGIN[3] + BAT_AXIS[3] * t)
        end
        vise.log(string.format("[taco] s %.2f | perto %s | ponta %s | bola %s", c.since, rel(bone(0.35)), rel(bone(0.95)), rel(bx, by, bz)))
        if not c.said and game.hit == nil then
            local gap, along = bat_gap(me, bx, by, bz)
            if gap < c.gap then
                c.gap, c.at, c.along, c.high = gap, c.since, along, bz - game.ground
            end
            if c.since >= CONTACT then
                c.said = true
                vise.log(string.format("[contato] menor %.0f cm aos %.2f s, a %.0f cm no taco, altura %.2f m; no contato %.0f cm",
                    c.gap * 100, c.at, c.along * 100, c.high, gap * 100))
            end
        end
        if c.since > 0.7 then
            game.contact = nil
        end
    end

    local wait = game.pending
    if wait then
        wait.left -= dt
        if wait.left <= 0.0 then
            game.pending = nil
            Som.play("sons_beisebol/tacada.wav")
            game.hit = launch(bx, by, bz, game.ground, wait.dx, wait.dy, wait.far, wait.angle)
            if wait.kind == "homerun" and game.hits == HITS_MARKED then
                cam.start()
                mourn()
                music.boost()
            elseif wait.kind == "hit" and game.hits == HITS_MARKED then
                cam.start()
                cam.wide = cam.id ~= nil
            end
            hud:speed(game.speed)
            game.sped = true
            if wait.kind == "foul" then
                -- falta conta strike, menos o terceiro
                game.match.strikes = math.min(game.match.strikes + 1, 2)
                show_state()
                note("FALTA!", 3)
            else
                -- na rebatida boa com defensor em campo, o resultado sai na disputa
                if wait.kind == "hit" and game.hits == HITS_MARKED and valid(game.fielder) then
                    game.fielding = { phase = "chase", clock = 0.0, order = REACT, t = 0.0, data = { distance = wait.far, timing = wait.timing } }
                else
                    call_pitch(wait.kind, { distance = wait.far, timing = wait.timing })
                end
                if (wait.kind == "hit" or wait.kind == "homerun") and game.hits == HITS_MARKED then
                    -- no home run ele da a volta toda sozinho
                    game.run = { delay = 0.6, time = 0.0, target = 1, auto = wait.kind == "homerun" }
                    advance_mates(wait.kind == "homerun")
                    game.back = nil -- nao volta para a posicao de rebatida
                end
            end
        end
    end

    local over = if game.hit == nil then game.pending == nil and game.t >= 1.3 else game.hit.done and game.fielding == nil
    if game.hit == nil and game.pending == nil and not game.sped and game.t >= 1.0 then
        game.sped = true
        hud:speed(game.speed)
    end
    if over then
        if game.hit == nil then
            if game.swung then
                call_pitch("strike_swing", { timing = game.timing })
            else
                call_pitch(if game.zone then "strike_looking" else "ball")
            end
        end
        game.t, game.hit, game.wait = nil, nil, PAUSE
        vise.native.call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", game.ball, false)
    end
end

local function tick(dt)
    local me = vise.native.call("PLAYER::PLAYER_PED_ID", "->h")
    local x, y, z = vise.native.call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", me, true)
    if x == 0 and y == 0 and z == 0 then
        return
    end
    Roupa.tick(dt) -- fora do jogo tambem: e quando a sua roupa volta
    if game == nil and not Roupa.busy() and vise.input.just_pressed("P") == true then
        local n = Roupa.save()
        note(if n then "Uniforme " .. n .. " guardado." else "Nao consegui guardar a roupa.", 5)
    end
    if not greeted then
        greeted = true
        set_blip()
        if field == nil then
            note("Va ate um lugar plano e aperte N para marcar o campo.", 8)
        end
    end

    if vise.input.just_pressed("B") then
        local now = vise.native.call("WEAPON::GET_SELECTED_PED_WEAPON", "h->u32", me)
        if now == nil or now == 0 or now == UNARMED then
            note("Pegue o taco no menu, segure na mao e aperte B.", 5)
        else
            bat = now
            vise.storage.set("beisebol_taco", bat)
            vise.log(string.format("[beisebol] taco 0x%08X", bat))
            note("Taco guardado. Ele vem sozinho quando o jogo comeca.", 5)
        end
    end

    if vise.input.just_pressed(KEY) then
        stop_game(nil)
        Circulo.hide()
        field = { x = x, y = y, z = z - 1.0 }
        drop_prompt()
        set_blip()
        note("Campo marcado aqui.", 5)
        vise.storage.set(SAVE, field)
    end

    if field == nil then
        return
    end
    local far = math.sqrt((x - field.x) ^ 2 + (y - field.y) ^ 2)
    if far < 120 and game == nil then
        circle()
    else
        Circulo.hide()
    end
    if game == nil and show ~= nil then
        show_end()
    end
    if game == nil then
        music.stop()
    end
    if game ~= nil then
        vise.events.emit("beisebol.jogando", {}) -- as bases brancas so aparecem com isto
        music.tick(dt)
        music.calm(game.run ~= nil or game.pending ~= nil)
        if not game.pitching then
            Taco.tick(me, bat, dt)
        end
        drop_prompt()
        if show ~= nil then
            show_aim(dt)
            if show ~= nil and show.pause then
                return
            end
        end
        if game.menu and not cam.intro then -- menu de inicio: a partida espera
            for _, name in ipairs({ "INPUT_MOVE_LR", "INPUT_MOVE_UD", "INPUT_JUMP", "INPUT_ENTER", "INPUT_ATTACK", "INPUT_AIM" }) do
                pcall(vise.native.call, "PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, vise.joaat(name), true)
            end
            local action, options = Menu.input(game.menu, dt)
            if action == "quit" then
                stop_game("Jogo encerrado.")
            elseif action == "start" then
                game.menu = nil
                game.innings, game.bat_first = options.innings, options.bat_first
                new_match()
                game.wait = 2.0
                vise.log(string.format("[beisebol] menu: %d entradas, comeca %s", options.innings, if options.bat_first then "rebatendo" else "arremessando"))
            end
            return
        end
        if game.pitching then
            game.pitching.time += dt
            if not game.pitching.ok and game.pitching.time > 3.0 then
                vise.log("[beisebol] o modo arremessador nao respondeu; entrada simulada")
                back_to_bat(rival_runs())
            end
            return
        end
        if game.pitch_due and game.sad == nil and game.back == nil and show == nil and not game.done and not cam.intro and game.run == nil and game.fielding == nil and game.t == nil
            and game.ped ~= nil and game.ball ~= nil and not Roupa.busy() and not hud:busy() then
            transition("TROCA DE LADO", "Sua vez de arremessar", 3.5, true, function()
                go_pitch(me)
            end)
            return
        end
        play(dt, me, x, y, z)
        -- circulo vermelho em quem esta na base
        if game ~= nil then
            for _, p in ipairs(game.mates or {}) do
                if valid(p.ped) then
                    local px, py, pz = vise.native.call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", p.ped, true)
                    for i = 0, 15 do
                        local a, c = i / 16 * 2 * math.pi, (i + 1) / 16 * 2 * math.pi
                        require("debug_draw").line({ px + math.cos(a) * 1.0, py + math.sin(a) * 1.0, pz - 0.93 },
                            { px + math.cos(c) * 1.0, py + math.sin(c) * 1.0, pz - 0.93 }, { color = "red", thickness = 4 })
                    end
                end
            end
        end
    elseif far <= RADIUS and math.abs(z - 1.0 - field.z) < 2.0 then
        if prompt == nil then
            prompt = Prompt.on(me, I.t("Jogar beisebol"))
        elseif Prompt.pressed(prompt) then
            drop_prompt()
            start_game(me, x, y, z)
        end
    else
        drop_prompt()
    end
end

-- o jogo comeca no campo marcado; a tecla N ainda muda de lugar ate o script recarregar
field = { x = HOME.x, y = HOME.y, z = HOME.z }

-- no arremesso e na defesa quem sabe onde cada um esta e o beisebol_defesa
local defense_map = -10.0
vise.events.on("beisebol.mapa", function(data)
    if game == nil or not game.pitching or type(data) ~= "table" then
        return
    end
    local e1x, e1y = BASES[1].x - HOME.x, BASES[1].y - HOME.y
    local e3x, e3y = BASES[3].x - HOME.x, BASES[3].y - HOME.y
    local det = e1x * e3y - e1y * e3x
    local dots = {}
    for _, d in ipairs(data.dots or {}) do
        local dx, dy = d[1] - HOME.x, d[2] - HOME.y
        table.insert(dots, { (dx * e3y - dy * e3x) / det, (e1x * dy - e1y * dx) / det, d[3] })
    end
    hud:map(dots)
    defense_map = vise.time.clock()
end)
local function defending()
    return game ~= nil and game.pitching ~= nil and show == nil and vise.time.clock() - defense_map < 0.5
end

vise.events.on("beisebol.vez_ok", function()
    if game ~= nil and game.pitching then
        game.pitching.ok = true
    end
end)

vise.events.on("beisebol.fim_vez", function(res)
    local fine, why = pcall(function()
        if game ~= nil and game.pitching then
            local runs = if type(res) == "table" then tonumber(res.runs) or 0 else 0
            vise.log("[beisebol] sua vez no monte acabou: adversario marcou " .. runs)
            back_to_bat(runs)
        end
    end)
    if not fine then
        vise.log("[beisebol] erro ao voltar ao bastao: " .. tostring(why))
    end
end)

vise.on_tick(function()
    local now = vise.time.clock()
    local dt = math.clamp(now - last, 0.0, 0.1)
    last = now
    local seen, broke = pcall(cam.update, dt)
    if not seen then
        cam.drop()
        vise.log("[camera] erro: " .. tostring(broke))
    end
    pcall(function()
        if game == nil then
            art.show = nil
            return
        end
        -- so para ver a arte sem rebater: L1 + R1 juntos, ou tecla X, durante a partida
        local ok, both = pcall(function()
            return false -- atalho de teste desligado na versao publicada
        end)
        if ok and both and art.show == nil then
            art.test = not art.test
            art.start(if art.test then "homerun" else "grand-slam")
        end
        if game ~= nil and not game.pitching and show == nil then
            hud:sprites()
        elseif defending() then
            hud:map_sprite()
        end
        art.draw(dt)
    end)
    local fine, why = pcall(tick, dt)
    if not fine and not warned then
        warned = true
        vise.log("[beisebol] erro: " .. tostring(why))
    end
end)

vise.on_unload(function()
    music.stop()
    Circulo.hide()
    show_end()
    cam.drop()
    stop_game(nil)
    drop_prompt()
    if blip ~= nil then
        WorldNav.remove_blip(blip)
    end
end)

vise.log("[beisebol] prova 11 carregada (placar). Aperte N para marcar o campo.")

local draw_warned = false
if type(vise.ui) == "table" and type(vise.ui.on_hud) == "function" then
    vise.ui.on_hud(function()
        if show ~= nil then
            pcall(show_card)
        elseif game ~= nil and game.menu and not cam.intro then
            pcall(Menu.draw, game.menu)
        elseif defending() then
            pcall(function()
                hud:draw_map()
            end)
        elseif game ~= nil and not game.pitching then
            local fine, why = pcall(function()
                hud:draw()
            end)
            if not fine and not draw_warned then
                draw_warned = true
                vise.log("[beisebol] erro ao desenhar o placar: " .. tostring(why))
            end
        end
    end)
end
