-- Beisebol: menu de inicio, depois do giro no campo. Desfazer: restaurar o beisebol.luau *-antes-menu.

local I = require("beisebol_idioma")

local M = {}
local INNINGS = { 1, 3, 5, 9 }
local LANGS = { "auto", "pt", "en" }
local NAMES = { auto = "AUTOMATICO", pt = "PORTUGUÊS", en = "ENGLISH" }
-- o que voce escolheu fica para a proxima partida
local chosen = { first = 1, innings = 2, lang = 1 }

function M.new()
    return { row = 1, t = 0.0 }
end

local function pressed(key, pad)
    local ok, hit = pcall(vise.input.just_pressed, key)
    if ok and hit == true then
        return true
    end
    local okp, hitp = pcall(vise.input.pad_just_pressed, pad)
    return okp and hitp == true
end

-- devolve "start" (com as escolhas), "quit" ou nada
function M.input(menu, dt)
    menu.t += dt
    if menu.t < 0.4 then
        return nil
    end
    if pressed("BACKSPACE", "B") then
        return "quit"
    end
    if pressed("UP", "DPAD_UP") then
        menu.row = (menu.row - 2) % 4 + 1
    elseif pressed("DOWN", "DPAD_DOWN") then
        menu.row = menu.row % 4 + 1
    end
    local step = 0
    if pressed("LEFT", "DPAD_LEFT") then
        step = -1
    elseif pressed("RIGHT", "DPAD_RIGHT") then
        step = 1
    end
    local ok = pressed("RETURN", "A") or pressed("ENTER", "A") or pressed("SPACE", "A")
    if ok and menu.row < 4 then
        step = 1
    end
    if step ~= 0 then
        if menu.row == 1 then
            chosen.first = 3 - chosen.first
        elseif menu.row == 2 then
            chosen.innings = (chosen.innings - 1 + step) % #INNINGS + 1
        elseif menu.row == 3 then
            chosen.lang = (chosen.lang - 1 + step) % #LANGS + 1
            I.set(LANGS[chosen.lang])
            vise.events.emit("beisebol.idioma", { lang = LANGS[chosen.lang] })
        end
    end
    if ok and menu.row == 4 then
        return "start", { bat_first = chosen.first == 2, innings = INNINGS[chosen.innings] }
    end
    return nil
end

function M.draw(menu)
    local ui = vise.ui
    local vw, vh = ui.viewport_size()
    if not vw or vw <= 0 then
        return
    end
    local s = math.min(vw / 1920, vh / 1080)
    local ox, oy = (vw - 1920 * s) / 2, (vh - 1080 * s) / 2
    local function rect(x, y, w, h, r, g, b, a, round)
        ui.draw_rect(ox + x * s, oy + y * s, w * s, h * s, r, g, b, a, (round or 0) * s)
    end
    local function text(words, x, y, size, r, g, b)
        ui.draw_text_px(ox + x * s, oy + y * s, I.t(words), size * s, r, g, b, 1, 2, 0)
    end
    ui.draw_rect(0, 0, vw, vh, 0, 0, 0, 0.35, 0)
    rect(560, 220, 800, 620, 0.04, 0.07, 0.13, 0.94, 14)
    rect(560, 220, 800, 12, 0.95, 0.75, 0.2, 1)
    text("LEONIDA BASEBALL", 620, 262, 58, 1, 1, 1)
    local rows = {
        { "QUEM COMECA", if chosen.first == 1 then "ARREMESSANDO" else "REBATENDO" },
        { "ENTRADAS", tostring(INNINGS[chosen.innings]) },
        { "IDIOMA", NAMES[LANGS[chosen.lang]] },
        { "INICIAR PARTIDA", "" },
    }
    for i, row in ipairs(rows) do
        local y = 370 + (i - 1) * 100
        local on = i == menu.row
        rect(600, y, 720, 76, if on then 0.95 else 0.1, if on then 0.75 else 0.14, if on then 0.2 else 0.22, 1, 8)
        local c = if on then 0.05 else 1.0
        text(row[1], 630, y + 20, 34, c, c, c)
        if row[2] ~= "" then
            text("<  " .. row[2] .. "  >", 990, y + 20, 34, c, c, c)
        end
    end
    text("SETAS: ESCOLHER   ·   ENTER / XIS: CONFIRMAR   ·   BACKSPACE / BOLINHA: SAIR", 600, 790, 20, 0.65, 0.7, 0.8)
end

return M
