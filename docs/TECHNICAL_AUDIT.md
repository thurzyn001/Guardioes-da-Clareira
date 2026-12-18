# Auditoria Técnica — Guardiões da Clareira

Registro da auditoria completa de gameplay, animações, colisão, áudio, UI e origem dos assets realizada no projeto.

---

## 1. Bugs Encontrados e Corrigidos

### Bug 1 — Soft-lock de colisão e subida em pedras (`PlayerMovement`)
- **Passos para reproduzir:** Pular próximo a uma pedra (`Harvestable` com raio `7px`) quando o jogador (`CollisionShape2D` raio `5px`) está entre `11.0px` e `12.0px` de distância horizontal e altura `z_height` entre `3.2px` e `4.5px`.
- **Causa raiz:** `_update_rock_collision_mask()` desligava a máscara da camada `Rocks` em `z_height >= 3.2`, enquanto `_find_rock_under_player()` exigia `z_height >= 4.5` (`ROCK_TOP_HEIGHT - 2.0`) e distância `<= 11.0px` (menor que a soma dos raios `5 + 7 = 12.0px`). Ao cair dentro da zona morta, a colisão ligava com o jogador dentro da pedra.
- **Correção:** Unificado o limiar em `ROCK_PASS_HEIGHT = 4.5`, ampliado `ROCK_MOUNT_RADIUS` para `12.2` (`ROCK_DISMOUNT_RADIUS = 13.4`) e adicionado `_push_out_of_rock_overlap()` em `scripts/player_movement.gd`.

### Bug 2 — Soft-lock na ação de ferramenta (`Player` + `PlayerAnimator`)
- **Passos para reproduzir:** Acionar o uso de ferramenta (`Clique` ou `F`) repetidamente na mesma direção antes da transição completa de estado, ou interromper uma animação `action_*`.
- **Causa raiz:** `_play_state_anim("action")` checava `if anim_sprite.animation != target:` — se `anim_sprite.animation` já fosse `action_<dir>` (parado no último frame), `play()` não reiniciava e `animation_finished` nunca disparava, travando `_is_acting = true`.
- **Correção:** `PlayerAnimator.play_state_anim(..., force_restart = true)` reinicia no frame `0` e `player.gd` mantém um timer de segurança `action_timer` (`ACTION_MAX_DURATION = 0.35s`) para sempre liberar `_is_acting`.

### Bug 3 — Dessincronia vertical da ferramenta no ar (`PlayerToolController`)
- **Passos para reproduzir:** Pular (`Espaço`) e usar uma ferramenta (`Clique` / `F`) no meio do pulo.
- **Causa raiz:** `_play_tool_swing()` só definia `tool_pivot.position.y = BASE_TOOL_Y - _z_height` no início da animação; nos frames seguintes a ferramenta não acompanhava a queda da gravidade.
- **Correção:** `PlayerToolController.sync_swing_height(z_height)` sincroniza `tool_pivot.position.y` em todo `_physics_process` enquanto `_is_acting` está ativo.

### Bug 4 — Direção invertida ao equilibrar na beira da pedra (`Player` + `PlayerAnimator`)
- **Passos para reproduzir:** Subir em uma pedra, andar para a borda diagonal noroeste ou sudeste (`teeter`) e parar.
- **Causa raiz:** `player.gd` sobrescrevia `anim_sprite.flip_h = teeter_vec.x < 0.0` ignorando a tabela `DIR_FLIP_H` (que já espelha os setores `3, 4, 5`).
- **Correção:** Uso consistente de `_anim.body_sector = _anim.vector_to_sector(teeter_vec)` seguido de `_apply_body_orientation()`.

### Bug 5 — Fidget ativo mantido ao sofrer `bonk` (`Player`)
- **Passos para reproduzir:** Esperar um fidget (`PLAY_TOOL` / `STRETCH`) e iniciar sprint contra um obstáculo imediatamente.
- **Causa raiz:** `_trigger_bonk()` não chamava `_cancel_fidget()`, mantendo o tween de arremesso da ferramenta ativo durante a queda.
- **Correção:** `_trigger_bonk()` agora chama `_cancel_fidget()` e limpa `_is_acting`.

### Bug 6 — Z-order da bolha de sono e respiração olhando para o norte (`PlayerCameraFX`)
- **Passos para reproduzir:** Virar o personagem para `up` ou `up_side` e esperar exaustão (`breath_particles`) ou dormir (`sleep_bubble`).
- **Causa raiz:** `BreathParticles` (`z_index = 4`) e `SleepBubble` (`z_index = 6`) desenhavam por cima da nuca do personagem quando de costas.
- **Correção:** `PlayerCameraFX.update_floating_widgets()` aplica `z_index = -1` quando `facing_away` (`up` ou `up_side`) e restaura `4`/`6` nas demais direções.

### Bug 7 — Fresta potencial nos cantos de `WorldBounds` e respawns inválidos (`main.tscn`, `world_spawner.gd`)
- **Passos para reproduzir:** Andar até os extremos `x = ±496, y = ±496` ou derrubar recursos e pausar o jogo (`Esc`).
- **Causa raiz:** `Wall_2` e `Wall_3` tinham altura `960` (frente a `1024` de vão entre `Wall_0` em `-516` e `Wall_1` em `496`), e `world_spawner.gd` usava `create_timer(8.0)` com `process_always = true` (contando tempo pausado), além de iterar nós transitórios (`WindGust`, `FallingLeaf`, `DeepForestBorder`) na checagem de distância e não validar colisores físicos em respawns.
- **Correção:** Paredes laterais ampliadas para `size = Vector2(32, 1180)`, timer ajustado para `create_timer(8.0, false)`, checagem de distância filtrada por `Harvestable`/`GrassTuft`/`pickups` e proteção contra spawn em cima de `lore_signs`, `world_chests`, `beach_palms` ou corpos físicos via `PhysicsShapeQueryParameters2D`.

### Bug 8 — Duplicação ou travamento de pickups com inventário parcial/cheio (`pickup.gd`)
- **Passos para reproduzir:** Deixar `17` slots cheios e `1` slot com `97` pedras, então coletar um pickup de `amount = 5`.
- **Causa raiz:** `Pickup` só fazia `queue_free()` quando `leftover == 0`, deixando `amount` original (`5`) no chão após adicionar `2` ao inventário (duplicando `2` pedras a cada frame), além de puxar indefinidamente itens sem espaço.
- **Correção:** `InventoryManager` expõe `has_space_for()`/`get_available_space_for()`, `Pickup` atualiza `amount = leftover` em coletas parciais, clampa a posição nos limites jogáveis (`WorldLayout`) e exibe aviso flutuante `"Inventário cheio!"` sem imantar sem espaço.

### Bug 9 — Loop de `lantern_buzz.wav`, clique no loop de `wind_grass.wav` e sobreposição de UI/cursor
- **Causa raiz:** `lantern_buzz.wav` usa compressão QOA (`compress/mode=2`), então `dup.data.size() / 2` truncava o loop de `2.0s` para `~0.39s`; `wind_grass.wav` tinha descontinuidade de `0.1224` entre último e primeiro sample; `NowPlayingToast` disparava novamente a cada repetição no modo `Selecione`; pássaros tocavam com o jogo pausado; `DevMusicPanel` interceptava `Esc` abrindo pausa em vez de fechar primeiro; `CursorDot` escondia o cursor do sistema durante leitura de placas e no painel de música; `InventorySlotButton` ainda usava drag preview `20x20` com filtro linear.
- **Correção:** Cálculo correto de `loop_end` via `get_length() * mix_rate`, fade cosseno de `40ms` (`882` samples) nas pontas de `wind_grass.wav`, throttle de `65ms` anti-empilhamento em `AudioManager.play_sfx`, supressão do toast na repetição de `MusicMode.SELECT`, bloqueio de pássaros durante pausa, fechamento prioritário de modais no `Esc`, atualização do `CursorDot` e drag preview `16x16` nearest-neighbor.

### Bug 10 — Sobreposição de código, fechamento por backdrop, `ChestModal` adaptativo, `CursorDot` e vazamentos no encerramento
- **Causa raiz:** `ChestModal._refresh()` ocultava fileiras extras sem mochila mas não chamava `_panel.reset_size()`; nem `InventoryUI` nem `ChestModal` fechavam ao clicar no backdrop escuro, e falhas de transferência rápida não exibiam feedback; `CursorDot` disparava `_play_click_pulse()` na ação `interact` (incluindo tecla `R`) e duplicava a checagem de `is_reading_sign`; `AudioManager`/bordas iniciavam playbacks em modo `headless`/`Dummy` sem loop de mixagem, deixando instâncias `AudioStreamPlaybackWAV` presas no `ObjectDB` ao encerrar; lógica de empilhamento/troca de slots estava duplicada entre `InventoryManager` e `WorldChest`, constantes espaciais replicadas em 7 scripts e `inventory_ui.gd` concentrava mais de 1.100 linhas.
- **Correção:** Adicionados `_fit_panel()`, clique no backdrop e feedback leve de baú/inventário cheio em `ChestModal` + clique no backdrop em `InventoryUI`; `CursorDot` agora pulsa apenas no clique esquerdo do mouse e delega a checagem a `InventoryUI.is_cursor_ui_open()` (incluindo `is_reading_sign`); `AudioManager.is_audio_output_active()` + `clear_shared_caches()` em `GrassTuft` e `PlayerBackVisuals` zeraram os avisos de `ObjectDB` no encerramento; extraídos `ItemCatalog`, `SlotOps`, `WorldLayout`, `HotbarHud`, `InventoryImportantTab` e `InventoryDropBar`.

### Bug 11 — Desfoque severo / *judder* ao correr em monitores maiores de 144 Hz (`project.godot`, `scenes/player.tscn`)
- **Sintoma:** Ao correr (`155,5 px/s` virtuais = `~622 px/s` físicos em `1920×1080`), o personagem e o cenário exibiam forte desfoque/imagem dupla em um monitor maior de `144 Hz`, enquanto em um notebook `1920×1080` menor de `60 Hz` a imagem permanecia nítida.
- **Causa raiz:**
  1. **Dessincronia `60 Hz` vs `144 Hz` (causa principal):** `physics/common/physics_interpolation` estava desativado (`false`), mantendo `Player` (`_physics_process`) a `60 Hz` enquanto o `Camera2D` (`position_smoothing_enabled = true`) rodava no modo padrão `IDLE` (`144 Hz` com V-Sync). A razão não-inteira `144 / 60 = 2,4` gerava cadência irregular `2-2-3`: o personagem ficava parado por 2–3 quadros enquanto a câmera seguia deslizando, e então saltava `+2,6` px virtuais (`+10,4` px físicos em 1080p) de uma vez — criando oscilação dente-de-serra a 60 Hz percebida pelo olho como desfoque/dupla imagem (inexistente em 60 Hz porque física e tela ficavam 1:1).
  2. **Snap por pixel virtual brigando com `canvas_items` (`snap_2d_transforms_to_pixel=true` e `snap_2d_vertices_to_pixel=true`):** em `1920×1080` (escala `4×`), arredondar transformações para inteiros virtuais forçava saltos de `4` em `4` (ou `8`) pixels físicos a 144 Hz (`1,08` px virtuais/quadro correndo, `0,67` andando), anulando a fluidez de alta taxa e somando *judder* extra.
  3. **Amplificação pelo tamanho físico do monitor:** na mesma resolução `1920×1080`, uma tela fisicamente maior aumenta a velocidade angular (`graus/s`) de cada salto de `4–10` pixels físicos no campo de visão (além de eventuais tempos de resposta/overdrive do próprio painel 144 Hz).
- **Correção:** Ativada a interpolação de física 2D (`physics/common/physics_interpolation=true`) em `project.godot`, desativados `snap_2d_transforms_to_pixel` e `snap_2d_vertices_to_pixel` (preservando `default_texture_filter=0` `Nearest` e `TileSetAtlasSource.use_texture_padding=true`), fixado `Camera2D.process_callback = 0` (`CAMERA2D_PROCESS_PHYSICS`) em `scenes/player.tscn`, sincronizados os tweens de golpe/recuo do jogador em `Tween.TWEEN_PROCESS_PHYSICS`, configurado `physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF` em nós animados por `_process` (fauna, pássaros, folhas, vento, bordas, grama, recursos estáticos, prompts e cursor) e adicionados `reset_physics_interpolation()` nos teleportes de save, multiplayer e spawn de `Pickup`. Coberto por asserções na suíte headless (`tests/run_tests.gd`).

---

## 2. Catálogo de Animações do Personagem (`resources/player_frames.tres`)

`player_sheet.png` possui `64×1440` px (`90` linhas de `4` quadros `16×16`). Todas as `90` linhas estão mapeadas em `18` estados × `5` direções base (`down`, `down_side`, `side`, `up_side`, `up`; as direções espelhadas usam `DIR_FLIP_H`):

| Estado | Linhas (sheet) | Padrão de frames | Loop | FPS | Observações |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `idle` | `0..4` | `[0, 1, 2, 0]` (`up*`: `[0, 1, 0, 0]`) | Sim | `4.5` | `idle_up` / `idle_up_side` repetem frame 0 (pode ganhar 3º frame distinto no futuro) |
| `walk` | `5..9` | `[0, 1, 2, 1]` | Sim | `10.0` | Consistente nas 5 direções |
| `run` | `10..14` | `[0, 1, 2, 1]` | Sim | `14.0` | Consistente nas 5 direções |
| `crouch_idle` | `15..19` | `[0, 1]` | Sim | `3.0` | 2 quadros sutis de respiração agachada |
| `crouch_walk` | `20..24` | `[0, 1, 2, 1]` | Sim | `9.5` | Consistente nas 5 direções |
| `jump_up` | `25..29` (cols `0,1`) | `[0, 1]` | Não | `10.0` | Subida do pulo |
| `jump_down` | `25..29` (cols `2,3`) | `[0, 1]` | Não | `10.0` | Descida do pulo |
| `action` | `30..34` (cols `0,1,2`) | `down`: `[0,1,2]`, demais: `[0,1,0]` | Não | `12.0` | `down_side`, `side`, `up_side`, `up` retornam ao quadro 0 no 3º frame |
| `tired` | `35..39` | `[0, 1, 2, 3]` | Sim | `6.0` | Usada em exaustão / baixa stamina |
| `sit` | `40..44` | `[0, 0, 2, 2]` | Sim | `2.5` | Cols `1` e `3` duplicam `0` e `2` para ritmo lento |
| `teeter` | `45..49` | `[0, 1, 2, 1]` | Sim | `10.0` | Equilíbrio na borda de pedras |
| `bonk` | `50..54` | `[0, 1, 2, 3]` | Não | `9.0` | Colisão frontal no sprint |
| `sleep` | `55..59` | `[0, 1, 2, 1]` | Sim | `3.0` | Sentado dormindo (com `SleepBubble`) |
| `sleep_fall` | `60..64` | `[0, 1, 2, 3]` | Não | `8.5` | Tombamento durante o sono |
| `dust_off` | `65..69` + `80..84` | `[0..7]` | Não | `5.2` | Sequência em 2 linhas levantando e batendo poeira |
| `stretch` | `70..74` | `[0, 1, 2, 3]` | Não | `3.4` | Fidget de espreguiçar |
| `foot_tap` | `75..79` | `[0, 1, 2, 1]` | Sim | `7.5` | Fidget de bater o pé |
| `play_tool` | `85..89` | `[0, 1, 2, 3]` | Não | `5.5` | Fidget jogando ferramenta para cima |

Nota sobre paleta do `player_sheet.png`: contém `14` cores visíveis com `3.875` pixels semitransparentes (apenas alphas `90` e `230` para suavização/sombra). Todos os `4` cantos de base das animações não apresentam deslocamentos verticais indevidos fora dos estados aéreos/queda.

---

## 3. Auditoria de Assets, Paleta, Áudio e Origem

### Origem e Licenciamento Atual
- Todos os **59 arquivos PNG** (`58` sprites em `assets/sprites/` + `assets/icon.png`), `assets/icon.ico` e **66 arquivos WAV** (`assets/audio/`) foram criados originalmente para o projeto.
- **Nenhum asset externo de terceiros** (spriters, freesound, fontes TTF/OTF externas) foi encontrado no repositório até o momento.

### Sistemas Recentes & Inventário de Sprites (`assets/sprites/`)
- **Sistemas documentados:** `WorldChest` + `ChestModal`, `PlacementGrid`, `IntroSequence`, `PlayerBackVisuals`, `PlayerBackpackRummage`, `SaveManager` + `SaveSlotsPanel`, `SouthBeachBorder` (rochedos contínuos, farol, escada quebrada, píer/barco WIP, ondas multi-fase e fauna costeira), `WorldKeyPrompt`, `ItemCatalog`, `SlotOps`, `WorldLayout`, `HotbarHud`, `InventoryImportantTab` e `InventoryDropBar`.
- **Personagem & sombras:** `player.png` (`16×16`, 11 cores), `player_sheet.png` (`64×1440`, 14 cores), `player_shadow.png` (`12×4`, 1 cor semitransparente).
- **Itens (`16×16`, sem pixels semitransparentes):** `stone.png`, `wood.png`, `grass.png`, `sap.png`, `stick.png`, `shell.png`, `chest.png`, `simple_torch.png`, `stone_axe.png`, `stone_pickaxe.png`, `stone_sword.png`.
- **UI (`assets/sprites/ui/`):** `speaker_high.png`, `speaker_mid.png`, `speaker_low.png`, `speaker_mute.png`, `prompt_interact.png`.
- **Mundo, floresta e praia:** `terrain_tiles.png`, `tree.png`, `rock.png`, `grass_tuft.png`, `grass_tuft_sheet.png`, `beach_grass_sheet.png`, `falling_leaf.png`, `falling_palm_leaf.png`, `deep_pine.png`, `deep_pine_alt.png`, `moss_wall.png`, `moss_pillar.png`, `lantern_post.png`, `lore_sign.png`, `lore_letter.png`, `starter_backpack.png`, `world_chest_open.png`, `palm_tree.png`, `palm_tree_alt.png`, `beach_rock.png`, `beach_flora_sheet.png`, `sea_cliff_left.png` (`400×230`), `sea_cliff_right.png` (`400×230`), `lighthouse.png` (`104×168`), `broken_stairs.png` (`88×66`), `pier_boat.png`, `pier_lantern_post.png`, `wilson.png`, `bottle_letter.png`.
- **Fauna (clareira e praia):** `acorn_nut.png`, `bird_sheet.png`, `butterfly_sheet.png`, `ladybug_sheet.png`, `raccoon_sheet.png`, `squirrel_sheet.png`, `worm_sheet.png`, `crab_sheet.png`, `fish_sheet.png`, `seagull_sheet.png`.
- **Consistência de pixel art:** Todos os itens, prompts e sprites recentes usam alpha binário (`0`/`255`) e contorno escuro quente consistente (`#452e3d` / tons arroxeados escuros). Os sprites iniciais do mundo (`tree`, `rock`, `deep_pine`, animais) possuem contorno suave com alguns pixels semitransparentes nas bordas — manter atenção caso queira uniformizar para alpha estritamente binário em revisões futuras de arte.

### Auditoria de Áudio (`assets/audio/`)
- **Músicas (`10` faixas):** `track_01.wav` a `track_10.wav` (`60.00s` cada, `22050 Hz` mono PCM, `2.584 KB` cada = `~25.8 MB` total).
  - Todas possuem `loop_step = 0.0000` (sem estalo nas extremidades).
  - RMS original variava entre `-24.8 dBFS` (`track_02`) e `-21.5 dBFS` (`track_05`). Normalizado via `gain_db` em `AudioCatalog.TRACK_INFOS` (`0.0` a `+2.8 dB`).
- **Ambiente (`32` arquivos, incluindo ondas, recuo, impacto nos rochedos e fauna costeira) e SFX (`24` arquivos):** `22050 Hz` mono PCM.
  - `wind_grass.wav` (`10.00s`) recebeu fade cosseno de `40 ms` (`882` samples) nas extremidades para zerar o clique de loop (`s0 = 0`, `s_end = 0`).
  - Os golpes (`axe_wood*`, `pick_stone*`, `bonk`, `rock_break`, `tree_break`) iniciam no transiente de ataque (esperado para SFX percussivo) e encerram próximos a zero (`<= 0.0038`).

#### Conversão futura das músicas de WAV para OGG Vorbis
O ambiente atual não possui `ffmpeg` nem `oggenc` instalados. Quando `ffmpeg` estiver disponível no PATH, execute no PowerShell na raiz do projeto para converter as 10 músicas (`~25.8 MB` → `~5 MB`) e depois atualize as extensões em `scripts/audio_catalog.gd` e reimporte no Godot:

```powershell
Get-ChildItem "assets\audio\music\*.wav" | ForEach-Object {
    $out = [System.IO.Path]::ChangeExtension($_.FullName, ".ogg")
    ffmpeg -y -i $_.FullName -c:a libvorbis -q:a 5 $out
}
```
