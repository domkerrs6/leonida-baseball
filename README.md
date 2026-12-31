# LEONIDA BASEBALL ⚾

> **Play a whole baseball match in Leonida.** Pitch, bat, run the bases and field, with its own scoreboard, mini map and match menu.

![release](https://img.shields.io/badge/release-beta-orange) ![game](https://img.shields.io/badge/GTA%20VI%20PC-1.0.2.1-blue) ![loader](https://img.shields.io/badge/VISE-0.7.1%2B-green) ![mode](https://img.shields.io/badge/story%20mode-only-lightgrey)

![Leonida Baseball](screenshots/thumbnail-baseball-gta6.jpg)

**[Português abaixo](#português)**

## What's in

- **A full match:** choose who bats first and play **1, 3, 5 or 9 innings**
- **Pitching:** aim, charge the power bar, and watch your arm get tired
- **Batting:** timing decides foul, weak hit, base hit or a rare home run
- **Running:** go to the next base or hold back
- **Fielding:** a full opposing team that throws you out or catches the ball in the air
- **Its own look:** intro flyover, scoreboard, mini map, home run banners
- **30 custom animations** and hit and glove sounds
- **English and Portuguese**, picked from the game language or in the menu

| | | |
|---|---|---|
| ![Screenshot](screenshots/screenshot-8.jpg) | ![Screenshot](screenshots/screenshot-28.jpg) | ![Screenshot](screenshots/screenshot-52.jpg) |
 | ![Screenshot](screenshots/screenshot-74.jpg) | ![Screenshot](screenshots/screenshot-92.jpg) | |

## Requirements

- GTA VI for PC, build **1.0.2.1**
- [VISE](https://github.com/letilav0/VISE) **0.7.1** or newer

## Installation

1. Close the game.
2. Copy the `scripts` and `mods` folders into the folder where VISE is installed.
3. Start the game.
4. Find the baseball icon on the map (Crystal Field), stand in the circle and press **F**.

## Controls

| Action | Keyboard | Controller |
|---|---|---|
| Swing | Left click / Space | A (✕) |
| Run to next base / go back | E / Q | RB / LB |
| Aim the pitch | Arrows | Left stick |
| Pitch power (hold, release) | Space | A (✕) |
| Throw to 1st / 2nd / 3rd / home | 1 / 2 / 3 / 4 | B / Y / X / A (○ △ □ ✕) |
| Quit the match | W, A, S or D | Hold B (○) |

## Known issues

- Beta: some situations are still being tested.
- If the menu and scoreboard disappear (low memory), close the game completely and open it again.
- Bats may pile up on the ground during a long match.
- Music is not included.

## Removing

Delete:

- `scripts/beisebol.luau`, `scripts/beisebol_arremesso.luau`, `scripts/beisebol_defesa.luau`
- `scripts/lib/beisebol_*.luau`, `scripts/lib/placar_hud.luau`
- `scripts/placar/`, `scripts/sons_beisebol/`
- `mods/stream/addon/custom@beisebol*.zcd`

No game files are replaced.

## Changelog

### 0.1 beta
- First public version: match, menu, pitching with fatigue, batting, running, fielding, scoreboard and mini map.

## Credits

- [VISE](https://github.com/letilav0/VISE) by letilav0 (MIT), required and not included
- Animations adapted from Mixamo

Fan-made, for story mode. Not affiliated with Rockstar Games or Take-Two.

---

## Português

> **Uma partida inteira de beisebol em Leonida.** Arremesse, rebata, corra as bases e defenda, com placar, mini mapa e menu próprios.

**O que tem:** partida de 1, 3, 5 ou 9 entradas; arremesso com mira, força e cansaço; rebatida no tempo certo (home run é raro); corrida nas bases; time adversário completo que elimina nas bases e pega a bola no ar; abertura, placar, mini mapa e letreiros próprios; 30 animações; português e inglês.

**Precisa de:** GTA VI PC 1.0.2.1 e VISE 0.7.1 ou mais novo.

**Instalar:** feche o jogo, copie as pastas `scripts` e `mods` para a pasta do VISE e abra o jogo. Ache o ícone de beisebol no mapa, entre no círculo e aperte **F**. Os controles são os da tabela acima.

**Problemas conhecidos:** versão beta; se o menu e o placar sumirem (pouca memória), feche o jogo por completo e abra de novo; tacos podem se acumular no chão; músicas não incluídas.

**Remover:** apague os arquivos listados em *Removing*. Nenhum arquivo do jogo é substituído.
