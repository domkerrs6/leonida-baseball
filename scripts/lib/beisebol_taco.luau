-- Move o taco na mao do Jason. Usado pelo beisebol_calibrar (tecla Z).
-- Desfazer: apagar este arquivo e o beisebol_calibrar.luau.

local T = {}
local HAND = "SKEL_R_Hand"
local call = function(name, sig, ...)
    return vise.native.call(name, sig, ...)
end

-- o ATTACH nao documenta se o giro e em graus ou radianos nem a ordem dos eixos: experimenta e confere
local CANDIDATES = {}
for _, deg in ipairs({ false, true }) do
    for _, p in ipairs({ { 2, 1, 3 }, { 1, 2, 3 }, { 3, 1, 2 }, { 1, 3, 2 }, { 2, 3, 1 }, { 3, 2, 1 } }) do
        table.insert(CANDIDATES, { deg = deg, p = p })
    end
end
local fit, trying, best, failed, said = nil, 0, nil, false, false

local function vec(name, sig, ...)
    local x, y, z = call(name, sig, ...)
    return { x, y, z }
end

-- posicao e eixos do taco no referencial da mao
local function relative(me, weapon)
    local bone = vise.joaat(HAND)
    local function hand(x, y, z)
        return vec("PED::GET_PED_BONE_COORDS", "h,u32,v3->v3", me, bone, x, y, z)
    end
    local function bat(x, y, z)
        return vec("ENTITY::GET_OFFSET_FROM_ENTITY_IN_WORLD_COORDS", "h,v3->v3", weapon, x, y, z)
    end
    local o, w = hand(0, 0, 0), bat(0, 0, 0)
    local hx, hy, hz = hand(1, 0, 0), hand(0, 1, 0), hand(0, 0, 1)
    local function inhand(v) -- vetor do mundo -> referencial da mao
        local out = {}
        for i, h in ipairs({ hx, hy, hz }) do
            out[i] = v[1] * (h[1] - o[1]) + v[2] * (h[2] - o[2]) + v[3] * (h[3] - o[3])
        end
        return out
    end
    local function diff(a, b)
        return { a[1] - b[1], a[2] - b[2], a[3] - b[3] }
    end
    local cols = { inhand(diff(bat(1, 0, 0), w)), inhand(diff(bat(0, 1, 0), w)), inhand(diff(bat(0, 0, 1), w)) }
    local m = {}
    for i = 1, 3 do
        m[i] = { cols[1][i], cols[2][i], cols[3][i] }
    end
    return inhand(diff(w, o)), m
end

-- angulos (por eixo) tais que m = R(p1) R(p2) R(p3)
local function angles(m, c)
    local i, j, k = c.p[1], c.p[2], c.p[3]
    local sign = if (j - i) % 3 == 1 then 1 else -1
    local out = { 0, 0, 0 }
    out[j] = math.asin(math.clamp(sign * m[i][k], -1, 1))
    out[i] = math.atan2(-sign * m[j][k], m[k][k])
    out[k] = math.atan2(-sign * m[i][j], m[i][i])
    if c.deg then
        out = { math.deg(out[1]), math.deg(out[2]), math.deg(out[3]) }
    end
    return out
end

local function attach(me, weapon, pos, m, c)
    local bone = call("PED::GET_PED_BONE_INDEX", "h,u32->i32", me, vise.joaat(HAND))
    local r = angles(m, c)
    call("ENTITY::ATTACH_ENTITY_TO_ENTITY", "h,h,i32,v3,v3,b,b,b,b,i32->", weapon, me, bone,
        pos[1], pos[2], pos[3], r[1], r[2], r[3], false, false, false, false, 2)
end

local grip, held = nil, nil -- como o jogo prendeu o taco que esta na mao

function T.forget()
    grip, held = nil, nil
end

-- o taco na mao, ou nil
function T.weapon(me)
    local weapon = call("WEAPON::GET_CURRENT_PED_WEAPON_ENTITY_INDEX", "h,i32->h", me, 0)
    if vise.native.handle_valid(weapon) ~= true or call("ENTITY::DOES_ENTITY_EXIST", "h->b", weapon) ~= true then
        return nil
    end
    return weapon
end

-- eixos da mao no mundo, para transformar um passo "para o corpo" em passo no referencial da mao
function T.inhand(me, v)
    local bone = vise.joaat(HAND)
    local function hand(x, y, z)
        return vec("PED::GET_PED_BONE_COORDS", "h,u32,v3->v3", me, bone, x, y, z)
    end
    local o = hand(0, 0, 0)
    local out = {}
    for i, h in ipairs({ hand(1, 0, 0), hand(0, 1, 0), hand(0, 0, 1) }) do
        out[i] = v[1] * (h[1] - o[1]) + v[2] * (h[2] - o[2]) + v[3] * (h[3] - o[3])
    end
    return out, o
end

-- chamar a cada tick; delta = deslocamento em metros no referencial da mao. Devolve o estado
function T.move(me, weapon, delta)
    local pos, m = relative(me, weapon)
    if held ~= tostring(weapon) then
        held, grip = tostring(weapon), { pos = pos, m = m }
        if fit == nil or failed then -- o jeito de prender so precisa ser descoberto uma vez
            fit, trying, best, failed = nil, 0, nil, false
        end
        vise.log(string.format("[taco] pega original: %.3f %.3f %.3f", pos[1], pos[2], pos[3]))
    end
    local want = { grip.pos[1] + delta[1], grip.pos[2] + delta[2], grip.pos[3] + delta[3] }
    local err = 0.0
    for i = 1, 3 do
        for j = 1, 3 do
            err += math.abs(m[i][j] - grip.m[i][j])
        end
    end
    local off = math.sqrt((pos[1] - want[1]) ^ 2 + (pos[2] - want[2]) ^ 2 + (pos[3] - want[3]) ^ 2)
    if fit == nil then
        if trying > 0 then
            local score = err + off * 10
            if best == nil or score < best.score then
                best = { score = score, c = CANDIDATES[trying], err = err, off = off }
            end
        end
        if trying < #CANDIDATES then
            trying += 1
            attach(me, weapon, want, grip.m, CANDIDATES[trying])
            return "medindo"
        end
        fit, failed = best.c, best.err > 0.3 or best.off > 0.05
        vise.log(string.format("[taco] prender: erro de giro %.2f, de posicao %.1f cm", best.err, best.off * 100))
        attach(me, weapon, want, grip.m, fit)
    end
    if failed then
        return "falhou"
    end
    if off > 0.006 or err > 0.1 then
        attach(me, weapon, want, grip.m, fit)
    end
    return "ok"
end

-- na partida: o ajuste que o Leo calibrou (metros, no referencial da mao direita)
local ADJUST = { -0.0155, -0.0055, -0.0574 }
local ORIGINAL = { 0.079, -0.027, 0.000 } -- onde o jogo prende o taco
local since, seen, broke = 0.0, nil, false

local function hold(me, bat, dt)
    local weapon = if call("WEAPON::GET_SELECTED_PED_WEAPON", "h->u32", me) == bat then T.weapon(me) else nil
    if weapon == nil then
        seen, since = nil, 0.0
        T.forget()
        return
    end
    if seen ~= tostring(weapon) then
        seen, since = tostring(weapon), 0.0
        T.forget()
    end
    since += dt
    if since < 0.8 then -- o taco ainda esta indo para a mao
        return
    end
    if held ~= tostring(weapon) then -- so comeca se o taco esta onde o jogo o prende (nunca soma duas vezes)
        local pos = relative(me, weapon)
        if math.sqrt((pos[1] - ORIGINAL[1]) ^ 2 + (pos[2] - ORIGINAL[2]) ^ 2 + (pos[3] - ORIGINAL[3]) ^ 2) > 0.03 then
            return
        end
    end
    T.move(me, weapon, ADJUST)
end

function T.tick(me, bat, dt)
    if bat == nil then
        return
    end
    local ok, why = pcall(hold, me, bat, dt)
    if not ok and not broke then
        broke = true
        vise.log("[taco] erro: " .. tostring(why))
    end
end

return T
