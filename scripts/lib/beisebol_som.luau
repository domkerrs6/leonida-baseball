-- Efeitos (tacada, luva) num canal separado da musica: audio.play corta o que estiver tocando,
-- audio.play_at toca por cima. O som sai na posicao do Jason, onde colocamos tambem o "ouvido".
-- Desfazer: restaurar os scripts anteriores e apagar este arquivo.

local S = {}

function S.play(path)
    local ok, why = pcall(function()
        local me = vise.native.call("PLAYER::PLAYER_PED_ID", "->h")
        local x, y, z = vise.native.call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", me, true)
        pcall(vise.audio.listener, x, y, z, 0.0)
        local id, reason = vise.audio.play_at(path, x, y, z, { near = 20.0, far = 200.0, volume = 1.5 })
        if not id then
            vise.log("[beisebol] som nao tocou: " .. path .. " " .. tostring(reason))
        end
    end)
    if not ok then
        vise.log("[beisebol] erro no som: " .. tostring(why))
    end
end

return S
