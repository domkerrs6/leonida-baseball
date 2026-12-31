-- O circulo de inicio do beisebol, igual ao do mod de tenis (tennis_anyone.luau): um marcador do proprio jogo,
-- o anel de luz amarelo. Desfazer: restaurar o beisebol.luau anterior e apagar este arquivo.

local C = {}
local record, looked, id = nil, false, nil

local function call(...)
    return vise.native.call(...)
end

-- o jogo so aceita o marcador com um registro dele, que se acha procurando na memoria (versao 1.0.2.1)
local function ready()
    if record == nil and not looked then
        looked = true
        local base = call("VISE::_GAME_IMAGE_BASE", "->u64")
        if type(base) == "string" and #base == 18 and type(vise.memory) == "table" then
            local start = tonumber(base:sub(-8), 16) + tonumber(base:sub(3, -9), 16) * 4294967296
            for _, part in ipairs({ { 0x29EB2A7, 32 }, { 0x29EAA80, 4096 }, { 0x29EBA70, 4096 }, { 0x29ECA60, 4096 } }) do
                local ok, bytes = pcall(vise.memory.read, start + part[1], part[2])
                for i = 16, ok and bytes ~= nil and part[2] - 8 or 0 do
                    if buffer.readu32(bytes, i) == 0x474B79D6 and buffer.readu32(bytes, i + 4) == 0x5BEAAD65 then
                        record = start + part[1] + i - 16
                        break
                    end
                end
                if record ~= nil then
                    break
                end
            end
        end
        vise.log("[beisebol] marcador do jogo: " .. tostring(record ~= nil))
    end
    return record ~= nil
end

function C.hide()
    if id then
        call("GRAPHICS::_REMOVE_MARKER", "i32->i32", id)
        id = nil
    end
end

-- chame enquanto o circulo deve aparecer; devolve false se o jogo nao der o marcador
function C.show(x, y, z)
    if id then
        return true
    end
    if not ready() then
        return false
    end
    local b = buffer.create(0x60)
    buffer.writeu32(b, 0x00, record % 4294967296)
    buffer.writeu32(b, 0x04, math.floor(record / 4294967296))
    buffer.writeu32(b, 0x08, vise.joaat("markertype_cylinder"))
    buffer.writef32(b, 0x18, x)
    buffer.writef32(b, 0x1C, y)
    buffer.writef32(b, 0x20, z)
    buffer.writeu32(b, 0x28, vise.joaat("COLOR_YELLOW_BRIGHT"))
    buffer.writef32(b, 0x48, 1.7) -- largura e altura iguais as do tenis
    buffer.writef32(b, 0x4C, 1.7)
    buffer.writef32(b, 0x50, 0.22)
    buffer.writef32(b, 0x58, 0.5)
    local new = call("GRAPHICS::_CREATE_MARKER", "sbuf->i32", b)
    if type(new) == "number" and new > 0 then
        id = new
        return true
    end
    return false
end

return C
