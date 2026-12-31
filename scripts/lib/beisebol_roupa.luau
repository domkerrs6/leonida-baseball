-- Beisebol: cada rebatedor entra com um visual (roupa, cabelo, rosto) copiado de um boneco escondido.
-- O 1o rebatedor e o Jason; depois vem os visuais 1, 2, 3 e repete. A sua roupa fica anotada em disco
-- e volta quando a partida acaba. Desfazer: restaurar E:\Backups-Mods\beisebol_roupa-antes-visual-boneco.luau.

local MODEL = vise.mm3_64("a_m_x_aa_activeweartennis_sport_mixed_mid_00")
local MOUND = { x = -3333.69, y = 4137.85 }
local STORE = "beisebol_roupa_original"
local UNIFORMS = "beisebol_uniformes" -- tecla P (guardado, hoje sem uso na partida)
local LOOKS = 3
local NONE16, NONE = string.rep("\0", 16), "0x0000000000000000"

local R = {}
local look, want, job = 0, nil, nil -- look 0 e a sua roupa
local cache = {} -- pecas de cada visual, para o mesmo rebatedor voltar igual
local retries = 0

local function log(text)
    vise.log("[visual-beisebol] " .. text)
end

local function nc(name, sig, ...)
    return pcall(vise.native.call, name, sig, ...)
end

local function me()
    return select(2, nc("PLAYER::PLAYER_PED_ID", "->h"))
end

local function valid(h)
    return type(h) == "string" and h ~= NONE16 and vise.native.handle_valid(h) == true
        and select(2, nc("ENTITY::DOES_ENTITY_EXIST", "h->b", h)) == true
end

local function release(coll)
    if coll then
        nc("MISC::_RELEASE_OUTFIT_COLLECTION", "i32->", coll)
    end
end

local function fresh()
    local ok, k = nc("MISC::_REQUEST_OUTFIT_COLLECTION", "->i32")
    return if ok and type(k) == "number" then k else nil
end

local function copy(ped)
    local k = fresh()
    if k and select(2, nc("MISC::_COPY_PED_OUTFIT_TO_COLLECTION", "h,i32->b", ped, k)) == true then
        return k
    end
    release(k)
    return nil
end

local function pieces(coll)
    local list = {}
    for i = 0, 200 do
        local ok, it = nc("VISE::_GET_OUTFIT_COLLECTION_ITEM", "i32,i32->u64", coll, i)
        if not ok or it == NONE then
            break
        end
        table.insert(list, it)
    end
    return list
end

local function saved()
    local ok, s = pcall(vise.storage.get, STORE)
    return if ok and type(s) == "string" and #s > 20 then s else nil
end

-- anota a sua roupa uma vez so; enquanto houver anotacao, nada escreve por cima
local function keep_own(ped)
    if saved() then
        return true
    end
    local k = copy(ped)
    if not k then
        return false
    end
    local list = pieces(k)
    release(k)
    pcall(vise.storage.set, STORE, table.concat(list, " "))
    return saved() ~= nil
end

local function finish()
    if job then
        if job.ped and valid(job.ped) then
            nc("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", job.ped, true, true)
            nc("PED::DELETE_PED", "buf->", buffer.fromstring(job.ped))
        end
        release(job.coll)
        job = nil
    end
end

local function start(ped, n)
    if n == 0 then
        local s = saved()
        if not s then
            look = 0
            return
        end
        job = { n = 0, t = 0.0, list = s }
        return
    end
    if not keep_own(ped) then
        log("nao consegui anotar a sua roupa; nada mudou")
        return
    end
    if cache[n] then
        job = { n = n, t = 0.0, list = cache[n] }
        return
    end
    local ok, x, y, z = nc("ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
    if not ok then
        return
    end
    -- bem atras do home: longe dos outros jogadores, que usam o mesmo modelo
    local dx, dy = x - MOUND.x, y - MOUND.y
    local d = math.max(math.sqrt(dx * dx + dy * dy), 0.01)
    x, y = x + dx / d * 22.0, y + dy / d * 22.0
    job = { n = n, t = 0.0, x = x, y = y, z = z }
    nc("VISE::_CREATE_PED", "u64,v3,f32->i32", MODEL, x, y, z, 0.0)
end

local function work(dt)
    job.t += dt
    if job.t > 12.0 then
        log("o visual " .. job.n .. " nao carregou")
        cache[job.n] = nil
        if job.n == 0 and retries < 5 then
            retries += 1
            want = 0 -- a sua roupa tem de voltar: tenta de novo
        end
        finish()
        return
    end
    if job.list and not job.filled then
        job.coll = job.coll or fresh()
        if not job.coll then
            return
        end
        for it in string.gmatch(job.list, "%S+") do
            if select(2, nc("MISC::_INSERT_OUTFIT_COLLECTION_ITEM", "i32,u64->b", job.coll, it)) ~= true then
                release(job.coll) -- peca ainda nao esta na memoria: tenta de novo
                job.coll = nil
                return
            end
        end
        job.filled = true
    elseif not job.list and not job.ped then
        local out = buffer.create(16)
        local ok, found = nc("PED::GET_CLOSEST_PED", "v3,f32,b,b,buf,b,b,b,b->b", job.x, job.y, job.z, 3.0, true, true, out, false, false, false, false)
        if ok and found == true then
            local h = buffer.readstring(out, 0, 16)
            if h ~= me() and valid(h) and tostring(select(2, nc("ENTITY::GET_ENTITY_MODEL", "h->u64", h))):upper() == tostring(MODEL):upper() then
                job.ped, job.seen = h, job.t
                nc("ENTITY::SET_ENTITY_VISIBLE", "h,b->", h, false)
            end
        end
    elseif not job.coll then
        if job.t - job.seen < 1.5 then -- espera a roupa do boneco carregar
            return
        end
        job.coll = copy(job.ped)
        if job.coll then
            cache[job.n] = table.concat(pieces(job.coll), " ")
        end
    elseif not job.loading then
        job.loading = select(2, nc("VISE::_LOAD_OUTFIT_COLLECTION", "i32->b", job.coll)) == true
    elseif not job.look then
        local ok, h = nc("MISC::_GET_APPEARANCE_OF_OUTFIT_COLLECTION", "i32->h", job.coll)
        if ok then
            job.look = h
        end
    elseif select(2, nc("MISC::_HAS_OUTFIT_REQUEST_LOADED", "h->b", job.look)) == true then
        nc("INVENTORY::_APPLY_INVENTORY_ITEM_TO_PED", "h,h,b->b", me(), job.look, false)
        look = job.n
        if look == 0 then
            retries = 0
            pcall(vise.storage.set, STORE, "")
            log("sua roupa de volta")
        else
            log("rebatedor com o visual " .. look)
        end
        finish()
    end
end

local turn = 0

function R.next()
    turn = (turn + 1) % (LOOKS + 1)
    want = turn
end

-- inicio da partida: o primeiro rebatedor e o proprio Jason
function R.start()
    turn = 0
    retries = 0
end

-- tecla P: guarda o que o Jason esta vestindo
function R.save()
    local k = copy(me())
    if not k then
        return nil
    end
    local list = pieces(k)
    release(k)
    if #list < 3 then
        return nil
    end
    local ok, all = pcall(vise.storage.get, UNIFORMS)
    all = if ok and type(all) == "table" then all else {}
    table.insert(all, table.concat(list, " "))
    pcall(vise.storage.set, UNIFORMS, all)
    return #all
end

function R.restore()
    turn = 0
    want = 0
end

function R.busy()
    return job ~= nil or want ~= nil
end

function R.tick(dt)
    local ped = me()
    -- os visuais sao do Jason; com a Lucia nada muda
    if select(2, nc("PED::IS_PED_MALE", "h->b", ped)) ~= true then
        return
    end
    if job then
        local ok, why = pcall(work, dt)
        if not ok then
            log("erro: " .. tostring(why))
            finish()
        end
    elseif want ~= nil then
        local n = want
        want = nil
        start(ped, n)
    end
end

if saved() then -- o jogo ou o script fechou no meio de uma partida: devolve
    want = 0
end

return R
