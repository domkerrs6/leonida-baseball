-- Beisebol: textos em portugues quando o jogo esta em portugues, em ingles nos outros idiomas.
-- I.t(texto) traduz na hora de mostrar. O menu pode forcar o idioma (auto, pt, en).
-- Desfazer: restaurar os scripts *-antes-menu.luau e apagar este arquivo.

local I = {}
local pref, game_pt, checked = "auto", true, -100.0
local PT = { [-1127942336] = true, [1875768843] = true, [5] = true }

function I.set(value)
    pref = if value == "pt" or value == "en" then value else "auto"
end

vise.events.on("beisebol.idioma", function(data)
    I.set(type(data) == "table" and data.lang)
end)

function I.english()
    if pref ~= "auto" then
        return pref == "en"
    end
    local now = vise.time.clock()
    if now - checked > 5.0 then
        local ok, id = pcall(vise.native.call, "LOCALIZATION::GET_CURRENT_LANGUAGE", "->i32")
        if ok and type(id) == "number" then
            game_pt, checked = PT[id] == true, now
        end
    end
    return not game_pt
end

-- trechos, do mais comprido para o mais curto (assim um nao estraga o outro)
local PAIRS = {
    { "Voce pegou! Bolinha 1a, triangulo 2a, quadrado 3a, xis home.", "You got it! Circle 1st, triangle 2nd, square 3rd, X home." },
    { "3 eliminados: trocou o lado e as bases ficam vazias.", "3 outs: sides change and the bases are cleared." },
    { "Pegue o taco no menu, segure na mao e aperte B.", "Get the bat from the menu, hold it and press B." },
    { "Va ate um lugar plano e aperte N para marcar o campo.", "Go to a flat spot and press N to mark the field." },
    { "Taco guardado. Ele vem sozinho quando o jogo comeca.", "Bat saved. You get it when the game starts." },
    { "Nao consegui chamar o arremessador ou a bola.", "Could not spawn the pitcher or the ball." },
    { "Sua vez de arremessar. Elimine tres.", "Your turn to pitch. Get three outs." },
    { "Mire no analogico, segure xis e solte.", "Aim with the stick, hold X and release." },
    { "Aperte W, A, S ou D para sair do jogo.", "Press W, A, S or D to quit the game." },
    { "ENTER: JOGAR DE NOVO   ·   W A S D: SAIR", "ENTER: PLAY AGAIN   ·   W A S D: QUIT" },
    { "Nao consegui chamar os jogadores.", "Could not spawn the players." },
    { "Nao consegui guardar a roupa.", "Could not save the outfit." },
    { "Nao consegui chamar a bola.", "Could not spawn the ball." },
    { "FORCA (segure e solte xis)", "POWER (hold and release X)" },
    { "CORRIDAS DO ADVERSARIO: ", "OPPONENT RUNS: " },
    { "Vai passar direto pela ", "Running past " },
    { "A bola ficou solta.", "The ball got loose." },
    { "Sua vez de arremessar", "Your turn to pitch" },
    { "Saiu do arremesso.", "Left the mound." },
    { "Corrida interrompida.", "Run stopped." },
    { "Campo marcado aqui.", "Field marked here." },
    { "OLHOU E NÃO GIROU", "CALLED, NO SWING" },
    { "VAI PARA A 1ª BASE", "GOES TO 1ST BASE" },
    { "CORRIDA NAS BASES", "RUNNING THE BASES" },
    { "TUCANOS NÃO MARCAM", "TUCANOS DON'T SCORE" },
    { "SUA VEZ DE REBATER", "YOUR TURN TO BAT" },
    { "PROXIMO REBATEDOR", "NEXT BATTER" },
    { "Adversario marcou ", "Opponent scored " },
    { "Voltando para a ", "Going back to " },
    { "Correndo para a ", "Running to " },
    { "Seguindo para a ", "Heading to " },
    { " E avanca para a ", " Press E to advance to " },
    { ". E avanca.", ". Press E to advance." },
    { "TUCANOS MARCAM ", "TUCANOS SCORE " },
    { "MELHOR REBATIDA: ", "BEST HIT: " },
    { "BASE POR BOLAS", "WALK" },
    { "GIROU NO VAZIO", "SWING AND MISS" },
    { "Pegou no ar!", "Caught in the air!" },
    { "Jogo encerrado.", "Game over." },
    { "TROCA DE LADO", "SIDES CHANGE" },
    { "Jogar beisebol", "Play baseball" },
    { "ARREMESSADOR", "PITCHER" },
    { "ARREMESSOS: ", "PITCHES: " },
    { "De volta na ", "Back to " },
    { "ELIMINADO na ", "OUT at " },
    { "SALVO na ", "SAFE at " },
    { "ELIMINADO", "OUT" },
    { "(Q volta)", "(Q goes back)" },
    { "FIM DE JOGO", "GAME OVER" },
    { "REBATEDOR", "BATTER" },
    { "Rebatedor ", "Batter " },
    { "REBATIDA!", "HIT!" },
    { "REBATEU!", "HIT!" },
    { "PERFEITA!", "PERFECT!" },
    { "ATRASADO", "LATE" },
    { "NO PONTO", "ON TIME" },
    { "Arremesso", "Pitching" },
    { "Uniforme ", "Outfit " },
    { " guardado.", " saved." },
    { "Beisebol", "Baseball" },
    { "VITÓRIA!", "VICTORY!" },
    { "BAIXO DO ", "BOTTOM OF INNING " },
    { "ALTO DO ", "TOP OF INNING " },
    { " CORRIDAS", " RUNS" },
    { " CORRIDA", " RUN" },
    { "ERROU!", "MISSED!" },
    { "CANSACO", "FATIGUE" },
    { "1a base", "1st base" },
    { "2a base", "2nd base" },
    { "3a base", "3rd base" },
    { "Defesa", "Fielding" },
    { "DERROTA", "DEFEAT" },
    { "PONTO! ", "RUN! " },
    { "HOJE: ", "TODAY: " },
    { "ARREM.", "PITCH" },
    { "BOLAS ", "BALLS " },
    { "FALTA!", "FOUL!" },
    { "FRACA", "WEAK" },
    { "Fraca", "Weak" },
    { "Falta", "Foul" },
    { "FORA ", "OUTS " },
    { "BOLA", "BALL" },
    { "CEDO", "EARLY" },
    { "Boa!", "Nice!" },
    -- menu
    { "QUEM COMECA", "YOU START" },
    { "ARREMESSANDO", "PITCHING" },
    { "REBATENDO", "BATTING" },
    { "ENTRADAS", "INNINGS" },
    { "IDIOMA", "LANGUAGE" },
    { "AUTOMATICO", "AUTOMATIC" },
    { "INICIAR PARTIDA", "START MATCH" },
    { "SETAS: ESCOLHER   ·   ENTER / XIS: CONFIRMAR   ·   BACKSPACE / BOLINHA: SAIR",
        "ARROWS: CHOOSE   ·   ENTER / X: CONFIRM   ·   BACKSPACE / CIRCLE: QUIT" },
}
table.sort(PAIRS, function(a, b)
    return #a[1] > #b[1]
end)

local cache = {}

function I.t(text)
    if type(text) ~= "string" or not I.english() then
        return text
    end
    local out = cache[text]
    if out then
        return out
    end
    out = text
    for _, p in ipairs(PAIRS) do
        local from = string.find(out, p[1], 1, true)
        while from do
            out = string.sub(out, 1, from - 1) .. p[2] .. string.sub(out, from + #p[1])
            from = string.find(out, p[1], from + #p[2], true)
        end
    end
    out = (string.gsub(out, "(%d+)º", "%1"))
    cache[text] = out
    return out
end

return I
