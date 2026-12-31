-- Prova 1 da defesa (modo misto), separada do beisebol.luau. Desfazer: apagar este arquivo.
-- Os defensores sao bots, vistos pela camera alta: o mais perto busca a bola e joga na base.
-- Comeca quando a rebatedora do modo arremessador acerta, ou com L1 + triangulo no campo (so para ver).

local Som = require("beisebol_som")
local I = require("beisebol_idioma")
local Debug = require("debug_draw")

local HOME = { x = -3346.83, y = 4124.44, z = 29.72 }
local BASES = { { x = -3305.03, y = 4126.49 }, { x = -3307.08, y = 4168.29 }, { x = -3348.88, y = 4166.24 }, { x = -3346.83, y = 4124.44 } }
local NAMES = { "1a base", "2a base", "3a base", "home" }
-- posicoes dos defensores: a = rumo a 1a base, b = rumo a 3a
local SPOTS = { { 0.97, 0.07 }, { 0.93, 0.62 }, { 0.62, 0.93 }, { 0.07, 0.97 }, { 0.45, 1.40 }, { 1.25, 1.25 }, { 1.40, 0.45 } }
local BALL = vise.mm3_64("prop_am_baseball_ball_01a")
local RUNNER = vise.mm3_64("a_f_x_aa_activeweartennis_sport_mixed_mid_00")
local FIELDER = vise.mm3_64("a_m_x_aa_activeweartennis_sport_mixed_mid_00")
local NONE = string.rep("\0", 16)
local GRAVITY, DECIDE, THROW_SPEED = 9.8, 1.5, 28.0
-- animacao 9 (medida no arquivo): a mao solta a bola aos 1,52 s, para 75 graus a esquerda do corpo
local THROW_RATE, THROW_SIDE = 1.6, math.rad(75)
local RELEASE = 1.52 / THROW_RATE

local play = nil

local function call(...)
    return vise.native.call(...)
end

local function note(text, seconds)
    if type(vise.gameui) == "table" and type(vise.gameui.notice) == "function" then
        pcall(vise.gameui.notice, "tip", I.t("Defesa"), I.t(text), nil, seconds or 4)
    end
    vise.log("[treino] " .. text)
end

local function valid(h)
    return type(h) == "string" and h ~= NONE and vise.native.handle_valid(h) == true and call("ENTITY::DOES_ENTITY_EXIST", "h->b", h) == true
end

local function coords(h)
    return call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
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

-- camera fixa no alto, atras do home, mostrando o campo todo
local function high_cam(given)
    local id = given or call("CAMERA::CREATE_CAMERA", "u32,b->i32", 0x19286A9, false)
    if type(id) ~= "number" or id <= 0 then
        return
    end
    local mx = HOME.x + 0.5 * (BASES[1].x - HOME.x) + 0.5 * (BASES[3].x - HOME.x)
    local my = HOME.y + 0.5 * (BASES[1].y - HOME.y) + 0.5 * (BASES[3].y - HOME.y)
    local d = math.sqrt((mx - HOME.x) ^ 2 + (my - HOME.y) ^ 2)
    local fx, fy = (mx - HOME.x) / d, (my - HOME.y) / d -- "para cima" na tela
    local x, y, z = HOME.x - fx * 22.0, HOME.y - fy * 22.0, HOME.z + 38.0
    play.cam = { id = id, fx = fx, fy = fy }
    call("CAMERA::SET_CAM_COORD", "i32,v3,b->", id, x, y, z, false)
    call("CAMERA::SET_CAM_ROT", "i32,v3,i32,b->", id, -math.rad(41), 0.0, math.atan2(-fx, fy) % (2 * math.pi), 2, false)
    call("CAMERA::SET_CAM_ACTIVE", "i32,b->", id, true)
    call("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", true, false, 0, true, false, 0)
end

-- volta para a camera do Jason deslizando
local function drop_cam(ease)
    if play and play.cam then
        call("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", false, ease > 0, ease, true, false, 0)
        call("CAMERA::DESTROY_CAM", "i32,b->", play.cam.id, false)
        play.cam = nil
    end
end

local function stop()
    if play == nil then
        return
    end
    for _, p in ipairs(play.peds) do
        pcall(remove, p.ped, "PED::DELETE_PED")
    end
    pcall(drop_cam, 0)
    pcall(remove, play.ball, "OBJECT::DELETE_OBJECT")
    play = nil
end

local function ground_point(a, b)
    return HOME.x + a * (BASES[1].x - HOME.x) + b * (BASES[3].x - HOME.x),
        HOME.y + a * (BASES[1].y - HOME.y) + b * (BASES[3].y - HOME.y)
end

local function pad(name, held)
    local ok, down = pcall(if held then vise.input.pad_is_down else vise.input.pad_just_pressed, name)
    return ok and down == true
end

-- atras do home, fora da vista: onde o corredor e a bola esperam a rebatida
local function hidden_spot()
    local mx = (BASES[1].x + BASES[3].x) / 2 - HOME.x
    local my = (BASES[1].y + BASES[3].y) / 2 - HOME.y
    local d = math.sqrt(mx * mx + my * my)
    return HOME.x - mx / d * 12.0, HOME.y - my / d * 12.0
end

-- chama todo mundo antes da rebatida, para a troca de camera nao esperar ninguem
local function prepare()
    local hx, hy = hidden_spot()
    play = { peds = {}, wanted = {}, ball = nil, asked = 0.0, clock = 0.0, phase = "load" }
    play.wanted[1] = { RUNNER, hx, hy, "runner" }
    for i = 1, 3 do
        table.insert(play.wanted, { FIELDER, BASES[i].x, BASES[i].y, "base" })
    end
    for _, i in ipairs({ 2, 3, 5, 6, 7 }) do
        local sx, sy = ground_point(SPOTS[i][1], SPOTS[i][2])
        table.insert(play.wanted, { FIELDER, sx, sy, "field" })
    end
    for i = 1, 3 do -- quem ja esta nas bases, escondido ate precisar (um lugar para cada, para nao confundir)
        table.insert(play.wanted, { RUNNER, hx + i * 4.0, hy, "extra" })
    end
    call("VISE::_CREATE_OBJECT", "u64,v3,b->i32", BALL, hx, hy, HOME.z + 1.0, false)
end

-- a rebatida: from = de onde a bola vem voando e quanto falta para cair; cam = camera do arremesso
local function launch(land, from, cam)
    local a, b = 0.25 + math.random() * 0.85, 0.25 + math.random() * 0.85
    local lx, ly = ground_point(a, b)
    if land then
        lx, ly = land.x, land.y
    end
    local head = if from then 10.0 else 1.5 -- quem rebateu ja saiu correndo durante a tacada
    from = from or { x = HOME.x, y = HOME.y, z = HOME.z + 1.0 }
    local carry = math.sqrt((lx - from.x) ^ 2 + (ly - from.y) ^ 2)
    local time = from.time
    if not time then
        local v = math.sqrt(GRAVITY * carry * carry / (2 * math.cos(math.rad(30)) ^ 2 * (1.0 + carry * math.tan(math.rad(30)))))
        time = carry / (v * math.cos(math.rad(30)))
    end
    time = math.max(time, 0.4)
    play.land, play.x, play.y, play.z, play.ground = { lx, ly }, from.x, from.y, from.z, HOME.z + 0.04
    play.vx, play.vy = (lx - from.x) / time, (ly - from.y) / time
    play.vz = (HOME.z - from.z + 0.5 * GRAVITY * time * time) / time
    play.goal, play.base = if math.sqrt((lx - HOME.x) ^ 2 + (ly - HOME.y) ^ 2) > 48 then 2 else 1, 1
    play.phase, play.clock, play.landed, play.bot_catch = "chase", 0.0, false, nil
    high_cam(cam)
    local rx, ry = BASES[1].x - HOME.x, BASES[1].y - HOME.y
    local rd = math.sqrt(rx * rx + ry * ry)
    local runner = play.peds[1].ped
    place(runner, HOME.x + rx / rd * head, HOME.y + ry / rd * head, HOME.z + 1.0)
    call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", runner, true)
    call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", play.ball, true)
    -- o defensor de campo mais perto de onde a bola vai cair
    local best = math.huge
    for i, p in ipairs(play.peds) do
        if p.kind == "field" then
            local w = play.wanted[i]
            local d = (w[2] - lx) ^ 2 + (w[3] - ly) ^ 2
            if d < best then
                best, play.chaser = d, p
            end
        end
    end
end
-- chama um boneco de cada vez e espera ele aparecer
local function load(dt)
    play.asked += dt
    local want = play.wanted[#play.peds + 1]
    if want then
        local model, x, y = want[1], want[2], want[3]
        if play.requested ~= #play.peds + 1 then
            play.requested = #play.peds + 1
            call("VISE::_CREATE_PED", "u64,v3,f32->i32", model, x, y, HOME.z + 0.5, 0.0)
        else
            local out = buffer.create(16)
            if call("PED::GET_CLOSEST_PED", "v3,f32,b,b,buf,b,b,b,b->b", x, y, HOME.z + 0.5, 3.0, true, true, out, false, false, false, false) == true then
                local h = buffer.readstring(out, 0, 16)
                local taken = h == call("PLAYER::PLAYER_PED_ID", "->h")
                for _, p in ipairs(play.peds) do
                    taken = taken or p.ped == h
                end
                if not taken and valid(h) and tostring(call("ENTITY::GET_ENTITY_MODEL", "h->u64", h)):upper() == tostring(model):upper() then
                    call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true)
                    call("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", h, true)
                    call("ENTITY::RESET_ENTITY_ALPHA", "h->", h)
                    call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", h, want[4] ~= "runner" and want[4] ~= "extra")
                    table.insert(play.peds, { ped = h, kind = want[4] })
                end
            end
        end
    end
    if not valid(play.ball) then
        local hx, hy = hidden_spot()
        local h = call("OBJECT::GET_CLOSEST_OBJECT_OF_TYPE", "v3,f32,u64,u64,b->h", hx, hy, HOME.z + 1.0, 4.0, BALL, 0, false)
        if valid(h) then
            play.ball = h
            call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true)
            call("ENTITY::SET_ENTITY_COLLISION", "h,b,b,b->", h, false, false, false)
            call("ENTITY::FREEZE_ENTITY_POSITION", "h,b->", h, true)
            call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", h, false)
        end
    end
    return #play.peds == #play.wanted and valid(play.ball)
end

local function circle(x, y, z, r, color)
    for i = 0, 15 do
        local a, c = i / 16 * 2 * math.pi, (i + 1) / 16 * 2 * math.pi
        Debug.line({ x + math.cos(a) * r, y + math.sin(a) * r, z }, { x + math.cos(c) * r, y + math.sin(c) * r, z }, { color = color, thickness = 4 })
    end
end

local function finish(safe, why)
    play.phase, play.after, play.safe = "end", 3.0, safe
    note(string.format("%s na %s! %s", if safe then "SALVO" else "ELIMINADO", NAMES[play.goal], why or ""), 4)
end

-- leva um boneco ate um ponto; se a tarefa do jogo nao o mover, o script empurra
local function go(p, tx, ty, dt)
    if not valid(p.ped) then
        return math.huge
    end
    local x, y, z = coords(p.ped)
    local dx, dy = tx - x, ty - y
    local d = math.sqrt(dx * dx + dy * dy)
    if d < 1.2 then
        return d
    end
    if not p.sent or math.sqrt((tx - p.sent[1]) ^ 2 + (ty - p.sent[2]) ^ 2) > 2.0 then
        p.sent, p.clock, p.from = { tx, ty }, 0.0, { x, y }
        call("TASK::TASK_GO_TO_COORD_ANY_MEANS", "h,v3,f32,h,b,u32,f32->", p.ped, tx, ty, HOME.z, 3.0, NONE, false, 0, -1.0)
        pcall(vise.native.call, "PED::FORCE_PED_MOTION_STATE", "h,u32,b,i32,b->b", p.ped, vise.joaat("motionstate_sprint"), false, 0, false)
    end
    p.clock += dt
    if p.clock >= 1.0 and not p.push then -- confere a cada segundo: parou ou anda devagar, o script empurra
        if math.sqrt((x - p.from[1]) ^ 2 + (y - p.from[2]) ^ 2) < 2.0 then
            p.push = true
        end
        p.clock, p.from = 0.0, { x, y }
    end
    if p.push then
        local step = math.min(5.5 * dt, d)
        call("ENTITY::SET_ENTITY_HEADING", "h,f32->", p.ped, math.atan2(-dx, dy) % (2 * math.pi))
        place(p.ped, x + dx / d * step, y + dy / d * step, z)
    end
    return d
end

local function run_runner(dt)
    local p = play.peds[1]
    if p.arrived then
        return
    end
    if go(p, BASES[play.base].x, BASES[play.base].y, dt) < 1.5 then
        if play.base >= play.goal then
            p.arrived = true
        else
            play.base += 1
        end
    end
end
-- os corredores que ja estavam nas bases andam o mesmo tanto que o rebatedor
local function run_extras(dt)
    for _, p in ipairs(play.peds) do
        if p.kind == "extra" and p.base then
            if go(p, BASES[p.base].x, BASES[p.base].y, dt) < 1.5 then
                if p.base >= p.goal then
                    p.base = nil
                    if p.goal == 4 and valid(p.ped) then -- anotou a corrida: sai do campo
                        call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", p.ped, false)
                        p.on = nil
                    end
                else
                    p.base += 1
                end
            end
        end
    end
end

-- coloca um boneco em cada base ocupada, um passo adiante dela
local function show_extras()
    local i = 0
    local taken = play.on_base
    play.on_base = nil
    for _, p in ipairs(play.peds) do
        if p.kind == "extra" and valid(p.ped) then
            i += 1
            local b = taken[i]
            p.on, p.base = b, nil
            if b then
                local at, to = BASES[b], BASES[b + 1]
                local dx, dy = to.x - at.x, to.y - at.y
                local d = math.sqrt(dx * dx + dy * dy)
                place(p.ped, at.x + dx / d * 1.8, at.y + dy / d * 1.8, HOME.z + 1.0)
                call("ENTITY::SET_ENTITY_HEADING", "h,f32->", p.ped, math.atan2(-dx, dy) % (2 * math.pi))
            end
            call("ENTITY::SET_ENTITY_VISIBLE", "h,b->", p.ped, b ~= nil)
        end
    end
end

local function fly(dt)
    play.vz -= GRAVITY * dt
    play.x += play.vx * dt
    play.y += play.vy * dt
    play.z += play.vz * dt
    if play.z <= play.ground then
        play.z, play.landed = play.ground, true
        if -play.vz > 1.5 then
            play.vz, play.vx, play.vy = -play.vz * 0.4, play.vx * 0.55, play.vy * 0.55
        else
            local keep = math.max(1.0 - 2.5 * dt, 0.0)
            play.vz, play.vx, play.vy = 0.0, play.vx * keep, play.vy * keep
        end
    end
end

-- voce (o arremessador) tambem pode buscar a bola: o direcional segue a camera alta
local function drive_me(dt, x, y)
    local lx, ly = 0.0, 0.0
    local ok1, ax = pcall(vise.input.pad_axis, "LX")
    local ok2, ay = pcall(vise.input.pad_axis, "LY")
    lx, ly = if ok1 then tonumber(ax) or 0.0 else 0.0, if ok2 then tonumber(ay) or 0.0 else 0.0
    local function key(k)
        local ok, down = pcall(vise.input.is_down, k)
        return ok and down == true
    end
    if key("A") then lx = -1.0 end
    if key("D") then lx = 1.0 end
    if key("S") then ly = -1.0 end
    if key("W") then ly = 1.0 end
    if lx * lx + ly * ly < 0.09 then
        play.mx = nil
        return
    end
    play.you = true
    local fx, fy = play.cam.fx, play.cam.fy
    local wx, wy = fy * lx + fx * ly, -fx * lx + fy * ly
    local len = math.sqrt(wx * wx + wy * wy)
    wx, wy = wx / len, wy / len
    local turn = math.atan2(-fx, fy)
    -- mede para onde ele foi de fato e corrige o desvio
    if play.mx == nil then
        play.mx, play.my, play.mt = x, y, 0.0
    else
        play.mt += dt
        if play.mt >= 0.2 then
            local mx, my = x - play.mx, y - play.my
            if mx * mx + my * my > 0.25 then
                local err = math.atan2(wy, wx) - math.atan2(my, mx)
                err = (err + math.pi) % (2 * math.pi) - math.pi
                play.bias = ((play.bias or 0.0) + 0.6 * err + math.pi) % (2 * math.pi) - math.pi
            end
            play.mx, play.my, play.mt = x, y, 0.0
        end
    end
    local c, s = math.cos(play.bias or 0.0), math.sin(play.bias or 0.0)
    local dx, dy = wx * c - wy * s, wx * s + wy * c
    local cfx, cfy = -math.sin(turn), math.cos(turn)
    local function control(name, value)
        call("PAD::SET_CONTROL_VALUE_NEXT_FRAME", "i32,u32,f32->b", 0, bit32.band(vise.joaat(name), 0xFFFFFFFF), value)
    end
    control("INPUT_MOVE_UD", -(dx * cfx + dy * cfy))
    control("INPUT_MOVE_LR", dx * cfy - dy * cfx)
    control("INPUT_SPRINT", 1.0)
end

-- base escolhida: bolinha=1a, triangulo=2a, quadrado=3a, xis=home (no teclado, 1 a 4)
local function picked()
    for n, b in ipairs({ { "B", "1" }, { "Y", "2" }, { "X", "3" }, { "A", "4" } }) do
        local ok, hit = pcall(vise.input.just_pressed, b[2])
        if pad(b[1]) or (ok and hit == true) then
            return n
        end
    end
    return nil
end

local function update(dt, me)
    play.clock += dt
    if play.phase == "load" then
        if load(dt) then
            play.phase = "ready"
        elseif play.asked > 16.0 then
            note("Nao consegui chamar os jogadores.", 5)
            local pitcher, hit = play.pitcher, play.pending
            stop()
            if pitcher and hit then
                if hit.cam then
                    call("CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", false, false, 0, true, false, 0)
                end
                vise.events.emit("beisebol.defesa_fim", { safe = true })
            end
        end
        return
    end
    if play.phase == "ready" then -- parados no campo, esperando a rebatida
        if play.on_base then
            show_extras()
        end
        local hit = play.pending
        if hit then
            play.pending = nil
            launch(hit.land, hit.from, hit.cam)
            for _, p in ipairs(play.peds) do
                if p.kind == "extra" and p.on then
                    p.goal = math.min(p.on + play.goal, 4)
                    p.base, p.sent, p.push = p.on + 1, nil, false
                end
            end
        end
        return
    end
    if play.phase == "end" then
        run_runner(dt)
        run_extras(dt)
        play.after -= dt
        if play.after <= 0 then
            local pitcher, safe, goal = play.pitcher, play.safe, play.goal
            stop()
            if pitcher then
                vise.events.emit("beisebol.defesa_fim", { safe = safe == true, base = goal })
            end
        end
        return
    end
    for _, name in ipairs({ "INPUT_JUMP", "INPUT_ENTER", "INPUT_ATTACK", "INPUT_SELECT_WEAPON", "INPUT_RELOAD", "INPUT_COVER", "INPUT_MELEE_ATTACK_LIGHT" }) do
        call("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, vise.joaat(name), false)
    end
    if play.phase ~= "chase" then -- so da para andar enquanto a bola esta solta
        for _, name in ipairs({ "INPUT_MOVE_UD", "INPUT_MOVE_LR", "INPUT_SPRINT" }) do
            call("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, vise.joaat(name), false)
        end
    end
    run_runner(dt)
    run_extras(dt)
    local h = play.chaser.ped
    local x, y, z = coords(h)
    -- a bola fica sempre marcada: anel em volta e um fio ate o chao
    circle(play.x, play.y, play.z, 0.25, "white")
    Debug.line({ play.x, play.y, play.z }, { play.x, play.y, HOME.z + 0.05 }, { color = "white", thickness = 2 })
    circle(x, y, z - 0.95, 1.3, "yellow") -- o defensor da jogada
    for _, p in ipairs(play.peds) do -- vermelho: quem esta nas bases e quem esta correndo
        if (p.kind == "base" or p.kind == "runner" or (p.kind == "extra" and p.on)) and p ~= play.chaser and valid(p.ped) then
            local px, py, pz = coords(p.ped)
            circle(px, py, pz - 0.93, 1.0, "red")
        end
    end
    if play.phase == "chase" then
        fly(dt)
        circle(play.x, play.y, HOME.z + 0.05, 0.6, "orange")
        go(play.chaser, if play.landed then play.x else play.land[1], if play.landed then play.y else play.land[2], dt)
        local d = math.sqrt((play.x - x) ^ 2 + (play.y - y) ^ 2)
        local mx, my, mz = coords(me)
        -- pegou antes de quicar: rebatedor eliminado (o bot deixa escapar algumas)
        local function caught(px, py, pz)
            return not play.landed and play.clock > 0.5 and math.sqrt((play.x - px) ^ 2 + (play.y - py) ^ 2) < 1.6 and play.z < pz + 1.6
        end
        if play.bot_catch == nil then
            play.bot_catch = math.random() < 0.6
        end
        local mine_air = play.you and caught(mx, my, mz)
        if mine_air or (play.bot_catch and caught(x, y, z)) then
            Som.play("sons_beisebol/luva.wav")
            call("TASK::CLEAR_PED_TASKS", "h->", h)
            play.x, play.y, play.z = call("PED::GET_PED_BONE_COORDS", "h,u32,v3->v3", if mine_air then me else h, vise.joaat("SKEL_R_Hand"), 0.08, 0, 0)
            finish(false, "Pegou no ar!")
            place(play.ball, play.x, play.y, play.z)
            return
        end
        if play.cam then
            drive_me(dt, mx, my)
        end
        if play.you then -- verde: voce indo buscar
            circle(mx, my, mz - 0.93, 1.2, "green")
        end
        if math.sqrt((play.x - mx) ^ 2 + (play.y - my) ^ 2) < 1.6 and play.z < mz + 1.3 and play.clock > 0.5 then
            play.phase, play.held, play.mine = "mine", 0.0, true
            Som.play("sons_beisebol/luva.wav")
            call("TASK::CLEAR_PED_TASKS", "h->", h)
            note("Voce pegou! Bolinha 1a, triangulo 2a, quadrado 3a, xis home.", 4)
        elseif d < 1.6 and play.z < z + 1.3 and play.clock > 0.5 then
            play.phase, play.held = "hold", 0.0
            Som.play("sons_beisebol/luva.wav")
            call("TASK::CLEAR_PED_TASKS_IMMEDIATELY", "h->", h)
        elseif play.clock > 15.0 then
            finish(true, "A bola ficou solta.")
        end
    elseif play.phase == "mine" then
        local mx, my, mz = coords(me)
        circle(mx, my, mz - 0.93, 1.2, "green")
        play.x, play.y, play.z = call("PED::GET_PED_BONE_COORDS", "h,u32,v3->v3", me, vise.joaat("SKEL_R_Hand"), 0.08, 0, 0)
        play.held += dt
        local n = picked()
        if n == nil and play.held >= 4.0 then
            n = play.goal -- demorou: joga sozinho na base do corredor
        end
        if n then
            local to = BASES[n]
            play.phase, play.t, play.pick = "mywindup", 0.0, n
            play.face = (math.atan2(-(to.x - mx), to.y - my) - THROW_SIDE) % (2 * math.pi)
            call("ENTITY::SET_ENTITY_HEADING", "h,f32->", me, play.face)
            pcall(vise.anim.play, me, "custom@beisebol_x09", "c", { blend_in = 0.0, blend_out = 0.0, rate = THROW_RATE, timeout = 1.0 })
        end
    elseif play.phase == "mywindup" then
        call("ENTITY::SET_ENTITY_HEADING", "h,f32->", me, play.face)
        play.x, play.y, play.z = call("PED::GET_PED_BONE_COORDS", "h,u32,v3->v3", me, vise.joaat("SKEL_R_Hand"), 0.08, 0, 0)
        play.t += dt
        if play.t >= RELEASE then
            local to = BASES[play.pick]
            local dist = math.sqrt((to.x - play.x) ^ 2 + (to.y - play.y) ^ 2)
            play.phase, play.t, play.time = "throw", 0.0, math.max(dist / THROW_SPEED, 0.3)
            play.from, play.to = { play.x, play.y, play.z }, { to.x, to.y, HOME.z + 1.2 }
            vise.log(string.format("[treino] voce jogou para a %s, %.0f m", NAMES[play.pick], dist))
        end
    elseif play.phase == "hold" then
        play.x, play.y, play.z = call("PED::GET_PED_BONE_COORDS", "h,u32,v3->v3", h, vise.joaat("SKEL_R_Hand"), 0.08, 0, 0)
        play.held += dt
        if play.held >= 0.3 then
            local to = BASES[play.goal]
            play.phase, play.t = "windup", 0.0
            play.face = (math.atan2(-(to.x - x), to.y - y) - THROW_SIDE) % (2 * math.pi)
            call("ENTITY::SET_ENTITY_HEADING", "h,f32->", h, play.face)
            pcall(vise.anim.play, h, "custom@beisebol_x09", "c", { blend_in = 0.0, blend_out = 0.0, rate = THROW_RATE, timeout = 1.0 })
        end
    elseif play.phase == "windup" then
        call("ENTITY::SET_ENTITY_HEADING", "h,f32->", h, play.face)
        play.x, play.y, play.z = call("PED::GET_PED_BONE_COORDS", "h,u32,v3->v3", h, vise.joaat("SKEL_R_Hand"), 0.08, 0, 0)
        play.t += dt
        if play.t >= RELEASE then
            local to = BASES[play.goal]
            local dist = math.sqrt((to.x - play.x) ^ 2 + (to.y - play.y) ^ 2)
            play.phase, play.t, play.time = "throw", 0.0, math.max(dist / THROW_SPEED, 0.3)
            play.from, play.to = { play.x, play.y, play.z }, { to.x, to.y, HOME.z + 1.2 }
            vise.log(string.format("[treino] bot jogou para a %s, %.0f m", NAMES[play.goal], dist))
        end
    elseif play.phase == "throw" then
        play.t += dt
        local s = math.min(play.t / play.time, 1.0)
        local f, to = play.from, play.to
        play.x = f[1] + (to[1] - f[1]) * s
        play.y = f[2] + (to[2] - f[2]) * s
        play.z = f[3] + (to[3] - f[3]) * s + 2.0 * s * (1.0 - s)
        if s >= 1.0 then
            Som.play("sons_beisebol/luva.wav")
            if play.mine then -- eliminado so se o corredor ainda ia chegar na base escolhida
                local n, p = play.pick, play.peds[1]
                local safe = n > play.goal or p.arrived == true or play.base > n
                if not safe then
                    play.goal = n
                end
                finish(safe, "")
            else
                finish(play.peds[1].arrived == true, "")
            end
        end
    end
    place(play.ball, play.x, play.y, play.z)
end
-- posicoes para o mini mapa do placar
local function send_map(me)
    local dots = {}
    local function add(h, kind)
        if valid(h) then
            local x, y = coords(h)
            table.insert(dots, { x, y, kind })
        end
    end
    local waiting = play.phase == "load" or play.phase == "ready"
    for _, p in ipairs(play.peds) do
        if p.kind == "base" or p.kind == "field" then
            add(p.ped, "team")
        elseif (p.kind == "runner" and not waiting) or (p.kind == "extra" and p.on) then
            add(p.ped, "foe")
        end
    end
    if waiting then
        table.insert(dots, { HOME.x, HOME.y, "foe" }) -- o rebatedor
    else
        table.insert(dots, { play.x, play.y, "ball" })
    end
    add(me, "me")
    vise.events.emit("beisebol.mapa", { dots = dots })
end

local last, warned = vise.time.clock(), false
vise.on_tick(function()
    local now = vise.time.clock()
    local dt = math.clamp(now - last, 0.0, 0.1)
    last = now
    local fine, why = pcall(function()
        local me = call("PLAYER::PLAYER_PED_ID", "->h")
        if play then
            update(dt, me)
            if play and play.pitcher then
                send_map(me)
            end
        elseif pad("LB", true) and pad("Y") then
            local x, y = coords(me)
            if math.sqrt((x - HOME.x) ^ 2 + (y - HOME.y) ^ 2) < 120.0 then
                warned = false -- cada tentativa registra o seu erro
                prepare()
                play.pending = {}
            end
        end
    end)
    if not fine then
        if not warned then
            warned = true
            vise.log("[treino] erro: " .. tostring(why))
        end
        pcall(stop)
    end
end)

-- o modo arremessador avisa: comecou (chame os bots), acertou (jogue) ou saiu (tire os bots)
local function on(event, fn)
    vise.events.on(event, function(data)
        local fine, why = pcall(fn, data)
        if not fine then
            vise.log("[treino] erro em " .. event .. ": " .. tostring(why))
            pcall(stop)
            pcall(call, "CAMERA::RENDER_SCRIPT_CAMS", "b,b,i32,b,b,i32->", false, false, 0, true, false, 0)
        end
    end)
end

on("beisebol.preparar", function()
    if not play then
        warned = false
        prepare()
        play.pitcher = true
    end
end)

on("beisebol.corredores", function(data)
    if play and type(data) == "table" and type(data.bases) == "table" then
        play.on_base = data.bases
    end
end)

on("beisebol.rebatida", function(hit)
    if type(hit) ~= "table" then
        return
    end
    if not play then
        warned = false
        prepare()
        play.pitcher = true
    end
    play.pending = { land = { x = hit.x, y = hit.y }, from = { x = hit.fx, y = hit.fy, z = hit.fz, time = hit.time }, cam = hit.cam }
end)

on("beisebol.cancelar", function()
    if play and play.pitcher and not play.pending and (play.phase == "load" or play.phase == "ready") then
        stop()
    end
end)
vise.on_unload(function()
    stop()
end)

vise.log("[treino] defesa carregada. Treino no controle: L1 + triangulo.")
