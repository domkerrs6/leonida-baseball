-- Prova 1 do modo arremessador, separada do beisebol.luau. Desfazer: apagar este arquivo.
-- No campo, fora de uma partida: L1 + quadrado (ou F6). Mira no analogico esquerdo (ou setas),
-- segure xis (ou espaco) para a forca e solte para arremessar. Segure circulo (ou Backspace) para sair.

local Som = require("beisebol_som")
local I = require("beisebol_idioma")
local Debug = require("debug_draw")

local HOME = { x = -3346.83, y = 4124.44, z = 29.72 }
local MOUND = { x = -3333.69, y = 4137.85, z = 30.05 }
local BALL = vise.mm3_64("prop_am_baseball_ball_01a")
local BASES = { { x = -3305.03, y = 4126.49 }, { x = -3307.08, y = 4168.29 }, { x = -3348.88, y = 4166.24 } }
local BATTER = vise.mm3_64("a_f_x_aa_activeweartennis_sport_mixed_mid_00")
local NONE = string.rep("\0", 16)
local UNARMED = 0x5595784F
local PITCH_RATE = 1.4 -- "Baseball Pitching" do Mixamo (x10)
local RELEASE, THROW = 61 / 30 / PITCH_RATE, 155 / 30 / PITCH_RATE -- a bola sai da mao / fim do movimento
local CHARGE = 0.9 -- segundos para a barra encher; depois ela volta, ate soltar
local SPOT_A, SPOT_B = 0.72, 0.80 -- o ponto pequeno da barra: soltar aqui quase nao deixa rebater
local BAT = 2824227162 -- o mesmo taco guardado pelo beisebol.luau
local SWING_RATE, CONTACT = 2.0, 26 / 30 / 2.0 -- tacada e segundos ate o taco cruzar o home
local HIT_TIME, HIT_SHOW = 3.4, 2.5 -- voo da rebatida e quanto dele aparece antes da camera de cima
local ZONE_W, ZONE_LOW, ZONE_HIGH = 0.35, 0.5, 1.4 -- meia largura, piso e teto da zona (m)
local AIM_W, AIM_LOW, AIM_HIGH = 0.8, 0.15, 1.9 -- ate onde a mira vai

-- do monte para o home, e a direita de quem arremessa
local dx, dy = HOME.x - MOUND.x, HOME.y - MOUND.y
local DIST = math.sqrt(dx * dx + dy * dy)
dx, dy = dx / DIST, dy / DIST
local rx, ry = dy, -dx
local FACE = math.atan2(-dx, dy) % (2 * math.pi)

local mode = nil
local thrown = 0 -- arremessos dados: cansa o braco
local function tired() -- 0 descansado, 1 esgotado
    return math.clamp((thrown - 5) / 25.0, 0.0, 1.0)
end
local waiting = nil -- enquanto voce defende: contagem guardada para voltar ao monte
local walk_runner

local function call(...)
    return vise.native.call(...)
end

local function note(text, seconds)
    if type(vise.gameui) == "table" and type(vise.gameui.notice) == "function" then
        pcall(vise.gameui.notice, "tip", I.t("Arremesso"), I.t(text), nil, seconds or 4)
    end
    vise.log("[arremesso] " .. text)
end

local function input(fn, name)
    local ok, value = pcall(vise.input[fn], name)
    return if ok then value else nil
end

local function valid(h)
    return type(h) == "string" and h ~= NONE and vise.native.handle_valid(h) == true and call("ENTITY::DOES_ENTITY_EXIST", "h->b", h) == true
end

local function place(h, x, y, z)
    call("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", h, x, y, z, false, false, false, 0.0)
end

local function remove(h, name)
    if valid(h) then
        call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true)
        call(name, "buf->", buffer.fromstring(h))
    end
end

-- ponto do alvo sobre o home: u para a direita, v altura
local function target(u, v)
    return HOME.x + rx * u, HOME.y + ry * u, HOME.z + v
end

local function stop()
    local m = mode
    if m == nil then
        return
    end
    mode = nil
    if m.match and not m.handoff then -- devolve a partida com o que o adversario marcou
        vise.events.emit("beisebol.fim_vez", { runs = m.match.runs })
    end
    if not m.handoff then
        vise.events.emit("beisebol.cancelar", {})
    end
    if m.cam then
        pcall(call, "CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", false, false, 0, true, false, 0)
        pcall(call, "CAMERA::DESTROY_CAM", "i32,b->", m.cam, false)
    end
    pcall(remove, m.ball, "OBJECT::DELETE_OBJECT")
    pcall(remove, m.batter, "PED::DELETE_PED")
    local me = call("PLAYER::PLAYER_PED_ID", "->h")
    pcall(vise.anim.stop, me, "custom@beisebol_x10", "c", 0.0)
    pcall(vise.anim.stop, me, "custom@beisebol_x08", "c", 0.0)
    if m.back then
        place(me, m.back[1], m.back[2], m.back[3])
    end
end

-- camera parada atras do arremessador, olhando para o home
local function camera()
    local id = call("CAMERA::CREATE_CAMERA", "u32,b->i32", 0x19286A9, false)
    if type(id) ~= "number" or id <= 0 then
        return nil
    end
    local px, py, pz = MOUND.x - dx * 3.2 + rx * 0.9, MOUND.y - dy * 3.2 + ry * 0.9, MOUND.z + 2.1
    local tx, ty, tz = HOME.x - px, HOME.y - py, HOME.z + 0.9 - pz
    call("CAMERA::SET_CAM_COORD", "i32,v3,b->", id, px, py, pz, false)
    call("CAMERA::SET_CAM_ROT", "i32,v3,i32,b->", id, math.atan2(tz, math.sqrt(tx * tx + ty * ty)), 0.0, math.atan2(-tx, ty) % (2 * math.pi), 2, false)
    call("CAMERA::SET_CAM_ACTIVE", "i32,b->", id, true)
    call("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", true, false, 0, true, false, 0)
    return id
end

local function start(me, x, y, z)
    -- o rebatedor fica de lado, com o taco cruzando o home
    local heading = math.atan2(dy, dx) % (2 * math.pi)
    local ax, ay = -math.sin(heading), math.cos(heading)
    mode = {
        back = { x, y, z }, u = 0.0, v = 0.95, phase = "load", asked = 0.0, t = 0.0, power = 0.0,
        balls = 0, strikes = 0, outs = 0, quit = 0.0, last = nil,
        stand = { HOME.x - ax * 0.77 - ay * -0.23, HOME.y - ay * 0.77 + ax * -0.23, HOME.z + 1.0 }, heading = heading,
    }
    call("WEAPON::SET_CURRENT_PED_WEAPON", "h,u32,b,i32,b,b,i32->", me, UNARMED, true, 0, false, false, 0)
    place(me, MOUND.x, MOUND.y, MOUND.z + 1.0)
    call("ENTITY::SET_ENTITY_HEADING", "h,f32->", me, FACE)
    call("VISE::_CREATE_OBJECT", "u64,v3,b->i32", BALL, MOUND.x, MOUND.y, MOUND.z + 1.0, false)
    call("VISE::_CREATE_PED", "u64,v3,f32->i32", BATTER, mode.stand[1], mode.stand[2], HOME.z + 0.1, heading)
    mode.cam = camera()
    vise.events.emit("beisebol.preparar", {}) -- os bots ja ficam no campo
    note("Mire no analogico, segure xis e solte.", 6)
end

local function load(dt, me)
    local m = mode
    m.asked += dt
    if not valid(m.ball) then
        local h = call("OBJECT::GET_CLOSEST_OBJECT_OF_TYPE", "v3,f32,u64,u64,b->h", MOUND.x, MOUND.y, MOUND.z + 1.0, 4.0, BALL, 0, false)
        if valid(h) then
            m.ball = h
            call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true)
            call("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", h, false, false, false)
            call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", h, true)
        end
    end
    if not valid(m.batter) then
        local out = buffer.create(16)
        if call("PED::GET_CLOSEST_PED", "v3,f32,b,b,buf,b,b,b,b->b", m.stand[1], m.stand[2], m.stand[3], 3.0, true, true, out, false, false, false, false) == true then
            local h = buffer.readstring(out, 0, 16)
            if h ~= me and valid(h) and tostring(call("ENTITY::GET_ENTITY_MODEL", "h->u64", h)):upper() == tostring(BATTER):upper() then
                m.batter = h
                call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true)
                call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", h, true)
                place(h, m.stand[1], m.stand[2], m.stand[3]) -- centro do corpo a 1 m do chao
                call("ENTITY::SET_ENTITY_HEADING", "h,f32->", h, m.heading)
                call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", h, true)
                call("ENTITY::RESET_ENTITY_ALPHA", "h->", h)
                call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", h, true)
                call("VISE::_GIVE_ITEM_TO_PED", "h,u32,i32,i32->i32", h, BAT, 1, 0)
                call("WEAPON::SET_CURRENT_PED_WEAPON", "h,u32,b,i32,b,b,i32->", h, BAT, true, 0, false, false, 0)
                pcall(vise.anim.play, h, "custom@beisebol_base", "posicao", { blend_in = 0.0, blend_out = 0.0, loop = true, timeout = 1.0 })
            end
        end
    end
    if valid(m.ball) and (valid(m.batter) or m.asked > 5.0) then
        m.phase = "aim"
        pcall(vise.anim.play, me, "custom@beisebol_x08", "c", { blend_in = 0.0, blend_out = 0.0, loop = true, timeout = 1.0 })
    elseif m.asked > 10.0 then
        note("Nao consegui chamar a bola.", 5)
        stop()
    end
end

local function line(ax, ay, az, bx, by, bz, color, thickness, seconds)
    Debug.line({ ax, ay, az }, { bx, by, bz }, { color = color, thickness = thickness, seconds = seconds })
end

-- zona de strike e mira desenhadas sobre o home
local function marks()
    local m = mode
    local ax, ay, az = target(-ZONE_W, ZONE_LOW)
    local bx, by, bz = target(ZONE_W, ZONE_LOW)
    local cx, cy, cz = target(ZONE_W, ZONE_HIGH)
    local ex, ey, ez = target(-ZONE_W, ZONE_HIGH)
    line(ax, ay, az, bx, by, bz, "white", 2)
    line(bx, by, bz, cx, cy, cz, "white", 2)
    line(cx, cy, cz, ex, ey, ez, "white", 2)
    line(ex, ey, ez, ax, ay, az, "white", 2)
    if m.phase == "aim" or m.phase == "charge" then
        local x1, y1, z1 = target(m.u - 0.12, m.v)
        local x2, y2, z2 = target(m.u + 0.12, m.v)
        local x3, y3, z3 = target(m.u, m.v)
        line(x1, y1, z1, x2, y2, z2, "yellow", 4)
        line(x3, y3, z3 - 0.12, x3, y3, z3 + 0.12, "yellow", 4)
    end
end

-- corredores do adversario (dentro da partida): quem passa da 3a marca
local function advance(game, bases)
    local moved = {}
    for _, b in ipairs(game.bases) do
        if b + bases >= 4 then
            game.runs += 1
        else
            table.insert(moved, b + bases)
        end
    end
    table.insert(moved, bases)
    game.bases = moved
end

walk_runner = function(game)
    local taken = {}
    for _, b in ipairs(game.bases) do
        taken[b] = true
    end
    local free = 1
    while taken[free] do
        free += 1
    end
    local moved = {}
    for _, b in ipairs(game.bases) do -- so anda quem e empurrado
        local to = if b < free then b + 1 else b
        if to >= 4 then
            game.runs += 1
        else
            table.insert(moved, to)
        end
    end
    table.insert(moved, 1)
    game.bases = moved
end

local function result()
    local m = mode
    local u, v = m.to_u, m.to_v
    local strike = math.abs(u) <= ZONE_W and v >= ZONE_LOW and v <= ZONE_HIGH
    if m.swing then
        strike = true -- balancou e nao acertou
    end
    local text
    if strike then
        m.strikes += 1
        text = "STRIKE " .. m.strikes
        if m.strikes >= 3 then
            m.outs += 1
            m.strikes, m.balls, text = 0, 0, "STRIKEOUT!"
        end
    else
        m.balls += 1
        text = "BOLA " .. m.balls
        if m.balls >= 4 then
            m.strikes, m.balls, text = 0, 0, "BASE POR BOLAS"
            if m.match then
                walk_runner(m.match)
                vise.events.emit("beisebol.corredores", { bases = m.match.bases })
            end
        end
    end
    m.last = { text = text, kmh = m.kmh, strike = strike, u = u, v = v }
    m.flash = vise.time.clock() + 1.8 -- letreiro grande no meio da tela
    note(string.format("%s  %d km/h", text, m.kmh), 3)
end

local function update(dt, me)
    local m = mode
    for _, name in ipairs({ "INPUT_MOVE_UD", "INPUT_MOVE_LR", "INPUT_SPRINT", "INPUT_JUMP", "INPUT_ENTER", "INPUT_ATTACK",
        "INPUT_AIM", "INPUT_MELEE_ATTACK_LIGHT", "INPUT_MELEE_ATTACK_HEAVY", "INPUT_RELOAD", "INPUT_SELECT_WEAPON" }) do
        call("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, vise.joaat(name), false)
    end
    m.quit = if input("pad_is_down", "B") == true or input("is_down", "BACKSPACE") == true then m.quit + dt else 0.0
    if m.quit > 1.0 then
        note("Saiu do arremesso.", 3)
        stop()
        return
    end
    -- se outra coisa tirou o Jason do monte (teleporte, outra partida) ou apertou para andar, o modo sai
    local x, y = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", me, true)
    local walk = false
    for _, key in ipairs({ "W", "A", "S", "D", "O", "F" }) do
        walk = walk or input("just_pressed", key) == true
    end
    if walk or math.sqrt((x - MOUND.x) ^ 2 + (y - MOUND.y) ^ 2) > 3.0 then
        note("Saiu do arremesso.", 3)
        if not walk then
            m.back = nil -- ja foi para outro lugar: nao puxar de volta
        end
        stop()
        return
    end
    if m.phase == "load" then
        load(dt, me)
        return
    end
    marks()
    if m.match then -- circulo vermelho na base ocupada
        for _, b in ipairs(m.match.bases) do
            local at = BASES[b]
            for i = 0, 15 do
                local a, c = i / 16 * 2 * math.pi, (i + 1) / 16 * 2 * math.pi
                line(at.x + math.cos(a) * 1.0, at.y + math.sin(a) * 1.0, HOME.z + 0.1, at.x + math.cos(c) * 1.0, at.y + math.sin(c) * 1.0, HOME.z + 0.1, "red", 4)
            end
        end
    end
    -- na captura do Mixamo o arremesso sai pelo lado esquerdo: durante ele o corpo fica de lado
    local throwing = m.phase == "windup" or m.phase == "fly" or m.phase == "rest"
    call("ENTITY::SET_ENTITY_HEADING", "h,f32->", me, if throwing then (FACE - math.rad(90)) % (2 * math.pi) else FACE)

    local hold = input("pad_is_down", "A") == true or input("is_down", "SPACE") == true
    if m.phase == "aim" or m.phase == "charge" then
        local lx = tonumber(input("pad_axis", "LX")) or 0.0
        local ly = tonumber(input("pad_axis", "LY")) or 0.0
        lx = if math.abs(lx) > 0.2 then lx else 0.0
        ly = if math.abs(ly) > 0.2 then ly else 0.0
        if input("is_down", "LEFT") == true then lx = -1.0 end
        if input("is_down", "RIGHT") == true then lx = 1.0 end
        if input("is_down", "DOWN") == true then ly = -1.0 end
        if input("is_down", "UP") == true then ly = 1.0 end
        m.u = math.clamp(m.u + lx * 0.9 * dt, -AIM_W, AIM_W)
        m.v = math.clamp(m.v + ly * 0.9 * dt, AIM_LOW, AIM_HIGH)
        local hx, hy, hz = call("PED::GET_PED_BONE_COORDS", "h,u32,v3->v3", me, vise.joaat("SKEL_R_Hand"), 0.08, 0, 0)
        place(m.ball, hx, hy, hz)
        if m.phase == "aim" then
            if hold and not m.held then
                m.phase, m.t, m.last = "charge", 0.0, nil
            end
        else
            m.t += dt
            local f = tired()
            local k = m.t / (CHARGE * (1.0 - 0.45 * f)) -- cansado, a barra corre mais
            m.power = math.min(k, 1.0)
            local over = k >= 1.0 -- bateu no maximo: passou do ponto
            if not hold or k >= 1.35 then
                -- quanto mais forte e mais cansado, menos preciso
                local spread = 0.06 + 0.10 * m.power + (if m.power > 0.85 then 0.22 else 0.0) + 0.18 * f
                m.to_u = m.u + (math.random() * 2 - 1) * spread
                m.to_v = math.max(m.v + (math.random() * 2 - 1) * spread, 0.05)
                m.kmh = math.floor(95 + 60 * m.power - 12 * f + 0.5)
                m.flight = 1.7 - 0.8 * m.power
                m.spot = m.power >= SPOT_A and m.power <= SPOT_B
                if m.spot then -- no ponto a bola tambem vai onde voce mirou
                    local s = 0.03 + 0.12 * f
                    m.to_u, m.to_v = m.u + (math.random() * 2 - 1) * s, m.v + (math.random() * 2 - 1) * s
                end
                if over and math.random() < 0.95 then -- passou do maximo: quase sempre sai da zona
                    if math.random() < 0.5 then
                        m.to_u = (if math.random() < 0.5 then -1 else 1) * (ZONE_W + 0.7)
                    else
                        m.to_v = ZONE_HIGH + 0.7
                    end
                end
                m.weak = m.power < 0.4
                thrown += 1
                local good = math.abs(m.to_u) <= ZONE_W and m.to_v >= ZONE_LOW and m.to_v <= ZONE_HIGH
                if not good then -- errou: a bola vai bem para fora, para dar para ver
                    if math.abs(m.to_u) > ZONE_W then
                        m.to_u = math.sign(m.to_u) * math.max(math.abs(m.to_u), ZONE_W + 0.6)
                    end
                    if m.to_v > ZONE_HIGH then
                        m.to_v = math.max(m.to_v, ZONE_HIGH + 0.6)
                    elseif m.to_v < ZONE_LOW then
                        m.to_v = 0.05 -- quica no chao
                    end
                end
                m.swing = valid(m.batter) and math.random() < (if good then (if m.weak then 0.97 else 0.85) else 0.25)
                -- bola fora ninguem alcanca; bola fraca e facil de rebater
                m.contact = m.swing and good and math.random() < (if m.spot then 0.2 + 0.3 * f elseif m.weak then 0.93 else 0.7)
                m.swung = false
                m.phase, m.t = "windup", 0.0
                pcall(vise.anim.play, me, "custom@beisebol_x10", "c", { blend_in = 0.0, blend_out = 0.0, rate = PITCH_RATE, timeout = 1.0 })
                vise.log(string.format("[arremesso] forca %.0f%%, mira %.2f %.2f", m.power * 100, m.u, m.v))
            end
        end
    elseif m.phase == "windup" then
        m.t += dt
        local hx, hy, hz = call("PED::GET_PED_BONE_COORDS", "h,u32,v3->v3", me, vise.joaat("SKEL_R_Hand"), 0.08, 0, 0)
        place(m.ball, hx, hy, hz)
        if m.t >= RELEASE then
            m.from = { hx, hy, hz }
            m.pos = { hx, hy, hz }
            m.phase, m.air = "fly", 0.0
        end
    elseif m.phase == "fly" then
        m.t += dt
        m.air += dt
        local s = math.min(m.air / m.flight, 1.0)
        local tx, ty, tz = target(m.to_u, m.to_v)
        local f = m.from
        local x = f[1] + (tx - f[1]) * s
        local y = f[2] + (ty - f[2]) * s
        local z = f[3] + (tz - f[3]) * s + (1.0 - m.power) * 2.4 * s * (1.0 - s)
        local wild = math.abs(m.to_u) > ZONE_W or m.to_v < ZONE_LOW or m.to_v > ZONE_HIGH
        line(m.pos[1], m.pos[2], m.pos[3], x, y, z, if wild then "red" else "white", if wild then 6 else 2, if wild then 1.2 else 0.5)
        m.pos = { x, y, z }
        place(m.ball, x, y, z)
        if m.swing and not m.swung and m.flight - m.air <= CONTACT then
            m.swung = true
            pcall(vise.anim.play, m.batter, "custom@beisebol", "tacada", { blend_in = 0.0, blend_out = 0.0, rate = SWING_RATE })
        end
        if s >= 1.0 then
            Som.play(if m.contact then "sons_beisebol/tacada.wav" else "sons_beisebol/luva.wav")
            if m.contact then
                -- sai para o campo, para o lado do monte, com ate 40 graus de desvio
                local turn = math.atan2(-dy, -dx) + math.rad(math.random(-40, 40))
                local carry = math.random(12, 55)
                m.from = { x, y, z }
                m.land = { x + math.cos(turn) * carry, y + math.sin(turn) * carry, HOME.z + 0.05 }
                m.high = 2.0 + carry * 0.12
                m.strikes, m.balls = 0, 0
                note("REBATEU!", 3)
                m.phase, m.air = "hit", 0.0
            else
                result()
                m.phase = "rest"
            end
        end
    elseif m.phase == "hit" then
        -- uns 2,5 segundos mostrando a tacada e a bola saindo; depois vem a camera de cima
        m.air += dt
        local s = math.min(m.air / HIT_TIME, 1.0)
        local f, to = m.from, m.land
        local x = f[1] + (to[1] - f[1]) * s
        local y = f[2] + (to[2] - f[2]) * s
        local z = f[3] + (to[3] - f[3]) * s + m.high * 4.0 * s * (1.0 - s)
        line(m.pos[1], m.pos[2], m.pos[3], x, y, z, "yellow", 3, 0.8)
        m.pos = { x, y, z }
        place(m.ball, x, y, z)
        if m.cam then -- a camera acompanha a bola sem sair do lugar
            local px, py, pz = MOUND.x - dx * 3.2 + rx * 0.9, MOUND.y - dy * 3.2 + ry * 0.9, MOUND.z + 2.1
            local k = math.min(m.air / 0.6, 1.0)
            local tx, ty, tz = HOME.x + (x - HOME.x) * k - px, HOME.y + (y - HOME.y) * k - py, HOME.z + 0.9 + (z - HOME.z - 0.9) * k - pz
            call("CAMERA::SET_CAM_ROT", "i32,v3,i32,b->", m.cam, math.atan2(tz, math.sqrt(tx * tx + ty * ty)), 0.0, math.atan2(-tx, ty) % (2 * math.pi), 2, false)
        end
        if m.air >= HIT_SHOW then
            -- a mesma camera passa para a defesa, que so a leva para o alto
            local hit = { x = to[1], y = to[2], fx = x, fy = y, fz = z, time = HIT_TIME - HIT_SHOW, cam = m.cam }
            waiting = { back = m.back, balls = m.balls, strikes = m.strikes, outs = m.outs, match = m.match, time = 0.0 }
            m.back, m.cam, m.handoff = nil, nil, true
            stop()
            vise.events.emit("beisebol.rebatida", hit)
        end
    elseif m.phase == "rest" then
        m.t += dt
        if m.t >= THROW + 0.3 and m.match and m.outs >= 3 then
            stop() -- tres eliminados: sua vez de rebater
            return
        end
        if m.t >= THROW - 0.05 then -- o clipe do arremesso acabou: sem intervalo parado
            m.phase = "aim"
            if m.swung then
                pcall(vise.anim.play, m.batter, "custom@beisebol_base", "posicao", { blend_in = 0.0, blend_out = 0.0, loop = true, timeout = 1.0 })
            end
            pcall(vise.anim.play, me, "custom@beisebol_x08", "c", { blend_in = 0.0, blend_out = 0.0, loop = true, timeout = 1.0 })
        end
    end
    m.held = hold
end

-- painel: contagem, forca e a zona ampliada com a mira
local function draw()
    local m, ui = mode, vise.ui
    if m == nil or m.phase == "load" then
        return
    end
    local vw, vh = ui.viewport_size()
    if not vw or vw <= 0 then
        return
    end
    local s = math.min(vw / 1920, vh / 1080)
    local function rect(x, y, w, h, r, g, b, a)
        ui.draw_rect(vw - (1920 - x) * s, vh - (1080 - y) * s, w * s, h * s, r, g, b, a, 4 * s)
    end
    local function text(x, y, words, size, r, g, b)
        ui.draw_text_px(vw - (1920 - x) * s, vh - (1080 - y) * s, I.t(words), size * s, r, g, b, 1, 2, 0)
    end
    if m.last and m.flash and vise.time.clock() < m.flash then
        local miss = not m.last.strike
        ui.draw_rect(vw / 2 - 380 * s, 150 * s, 760 * s, 150 * s, if miss then 0.55 else 0.05, if miss then 0.05 else 0.35, 0.08, 0.92, 10 * s)
        ui.draw_text_px(vw / 2 - 340 * s, 172 * s, I.t((if miss then "ERROU!  " else "") .. m.last.text), 84 * s, 1, 1, 1, 1, 2, 0)
    end
    local f = tired()
    rect(1540, 560, 340, 50, 0.04, 0.07, 0.12, 0.88)
    text(1560, 566, "CANSACO", 18, 1, 1, 1)
    rect(1660, 576, 200, 16, 0.2, 0.2, 0.25, 1)
    if f > 0 then
        rect(1660, 576, 200 * f, 16, 0.95, 0.75 - 0.55 * f, 0.2, 1)
    end
    rect(1540, 620, 340, 420, 0.04, 0.07, 0.12, 0.88)
    text(1560, 634, string.format("BOLAS %d  STRIKES %d  FORA %d", m.balls, m.strikes, m.outs), 22, 1, 1, 1)
    if m.match then
        text(1560, 696, "CORRIDAS DO ADVERSARIO: " .. m.match.runs, 18, 1, 0.8, 0.3)
    end
    -- zona ampliada: 150 pixels por metro, chao em y = 970
    local function sx(u) return 1710 + u * 150 end
    local function sy(v) return 970 - v * 150 end
    rect(sx(-ZONE_W), sy(ZONE_HIGH), ZONE_W * 2 * 150, (ZONE_HIGH - ZONE_LOW) * 150, 1, 1, 1, 0.18)
    if m.phase == "aim" or m.phase == "charge" then
        rect(sx(m.u) - 9, sy(m.v) - 9, 18, 18, 0.95, 0.75, 0.2, 1)
    end
    if m.last then
        local c = if m.last.strike then { 0.3, 0.85, 0.45 } else { 0.95, 0.4, 0.3 }
        rect(sx(m.last.u) - 8, sy(m.last.v) - 8, 16, 16, c[1], c[2], c[3], 1)
        text(1560, 668, m.last.text .. "  " .. m.last.kmh .. " km/h", 26, c[1], c[2], c[3])
    end
    rect(1560, 998, 300, 18, 0.2, 0.2, 0.25, 1)
    rect(1560 + 300 * SPOT_A, 992, 300 * (SPOT_B - SPOT_A), 30, 0.3, 0.9, 1.0, 1)
    local p = if m.phase == "aim" then 0.0 else m.power
    if p > 0 then
        rect(1560, 998, 300 * p, 18, 0.95, if p > 0.85 then 0.3 else 0.75, 0.2, 1)
        rect(1560 + 300 * p - 2, 992, 4, 30, 1, 1, 1, 1) -- onde a forca esta agora
    end
    text(1560, 1018, "FORCA (segure e solte xis)", 16, 0.7, 0.75, 0.82)
end

local last, warned = vise.time.clock(), false
vise.on_tick(function()
    local now = vise.time.clock()
    local dt = math.clamp(now - last, 0.0, 0.1)
    last = now
    local fine, why = pcall(function()
        local me = call("PLAYER::PLAYER_PED_ID", "->h")
        if mode then
            update(dt, me)
        elseif waiting then
            waiting.time += dt
            if waiting.time > 45.0 then -- a defesa nao respondeu
                if waiting.match then
                    vise.events.emit("beisebol.fim_vez", { runs = waiting.match.runs })
                end
                waiting = nil
                call("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", false, false, 0, true, false, 0)
            end
        elseif input("just_pressed", "F6") == true or (input("pad_is_down", "LB") == true and input("pad_just_pressed", "X") == true) then
            local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", me, true)
            if math.sqrt((x - HOME.x) ^ 2 + (y - HOME.y) ^ 2) < 120.0 then
                warned, thrown = false, 0
                start(me, x, y, z)
            end
        end
    end)
    if not fine then
        if not warned then
            warned = true
            vise.log("[arremesso] erro: " .. tostring(why))
        end
        pcall(stop)
    end
end)

local drawn_warned = false
if type(vise.ui) == "table" and type(vise.ui.on_hud) == "function" then
    vise.ui.on_hud(function()
        local fine, why = pcall(draw)
        if not fine and not drawn_warned then
            drawn_warned = true
            vise.log("[arremesso] erro no painel: " .. tostring(why))
        end
    end)
end

-- fim da defesa: volta ao monte com a mesma contagem
vise.events.on("beisebol.defesa_fim", function(res)
    local w = waiting
    if w == nil then
        return
    end
    waiting = nil
    local fine, why = pcall(function()
        local me = call("PLAYER::PLAYER_PED_ID", "->h")
        local outs = w.outs + (if type(res) == "table" and res.safe == false then 1 else 0)
        if w.match then
            if type(res) == "table" and res.safe == true and res.base then
                advance(w.match, res.base)
            end
            if outs >= 3 then
                place(me, w.back[1], w.back[2], w.back[3])
                vise.events.emit("beisebol.fim_vez", { runs = w.match.runs })
                return
            end
        end
        start(me, w.back[1], w.back[2], w.back[3])
        mode.balls, mode.strikes, mode.outs, mode.match = w.balls, w.strikes, outs, w.match
        if w.match then
            vise.events.emit("beisebol.corredores", { bases = w.match.bases })
        end
    end)
    if not fine then
        vise.log("[arremesso] erro ao voltar ao monte: " .. tostring(why))
        pcall(stop)
    end
end)

-- a partida passa a vez de arremessar
vise.events.on("beisebol.sua_vez", function()
    local fine, why = pcall(function()
        if mode or waiting then
            return
        end
        local me = call("PLAYER::PLAYER_PED_ID", "->h")
        local x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", me, true)
        warned = false
        vise.events.emit("beisebol.vez_ok", {})
        thrown = math.max(thrown - 8, 0) -- descansa um pouco enquanto o seu time rebate
        start(me, x, y, z)
        mode.match = { runs = 0, bases = {} }
        note("Sua vez de arremessar. Elimine tres.", 5)
    end)
    if not fine then
        vise.log("[arremesso] erro ao entrar na partida: " .. tostring(why))
        pcall(stop)
        vise.events.emit("beisebol.fim_vez", { runs = 0 })
    end
end)

vise.events.on("beisebol.encerrar", function()
    waiting, thrown = nil, 0
    if mode then
        mode.match = nil
        pcall(stop)
    end
end)

vise.on_unload(function()
    stop()
end)

vise.log("[arremesso] carregado. No campo: L1 + quadrado ou F6.")
