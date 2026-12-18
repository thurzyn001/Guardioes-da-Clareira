# Arquitetura do Guardiões da Clareira

Este documento descreve como o protótipo está organizado hoje. Ele é um mapa do código atual, não uma promessa de que tudo já está no lugar ideal.

## Visão geral

O jogo é um projeto Godot 4.8 em GDScript, com renderização GL Compatibility, viewport base de 480×270 (`stretch/mode = "canvas_items"`, `default_texture_filter = Nearest`) e interpolação de física 2D nativa (`physics/common/physics_interpolation = true`) para manter rolagem fluida e nítida em monitores de `60 Hz`, `120 Hz`, `144 Hz` ou mais. A experiência começa no menu principal e segue para uma única cena de mundo, onde jogador, recursos coletáveis, animais, floresta, inventário e áudio funcionam juntos.

> **Nota sobre renderização em altas taxas de atualização (`144 Hz+`):** `Player`, `Camera2D` (`CAMERA2D_PROCESS_PHYSICS`), `Pickup` e `RemotePlayer` rodam no clock de física e são interpolados suavemente pelo `RenderingServer` entre quadros, com `snap_2d_transforms_to_pixel` e `snap_2d_vertices_to_pixel` desativados (mantendo filtro `Nearest` e `use_texture_padding` no `TileSet`). Nós animados diretamente em `_process` (fauna, pássaros, folhas, vento, bordas, grama, prompts e `CursorDot`) usam `PHYSICS_INTERPOLATION_MODE_OFF`, e teleportes (carregamento de save, snapshot multiplayer e spawn de `Pickup`/`RemotePlayer`) chamam `reset_physics_interpolation()` (e `camera.reset_smoothing()` quando aplicável).

```mermaid
flowchart TD
    Menu["scenes/main_menu.tscn<br/>main_menu.gd"] --> Main["scenes/main.tscn"]
    Main --> Player["Player<br/>player.gd + 5 componentes"]
    Main --> Spawner["WorldSpawner<br/>world_spawner.gd + LoreLetterSpawner"]
    Main --> Forest["DeepForestBorder<br/>deep_forest_border.gd"]
    Main --> Beach["SouthBeachBorder<br/>south_beach_border.gd + Fauna praiana"]
    Main --> Ambience["NatureAmbience<br/>nature_ambience.gd"]
    Main --> UI["InventoryUI<br/>inventory_ui.gd + Importantes/Reader/Locator"]
    Spawner --> Harvestable["Tree / Rock<br/>harvestable.gd"]
    Harvestable --> Pickup["Pickup<br/>pickup.gd"]
    Player --> Inventory["Autoload Inventory<br/>inventory_manager.gd"]
    Pickup --> Inventory
    UI --> Inventory
    Player --> Audio["Autoload AudioManager<br/>audio_manager.gd + Catalog/Store"]
    UI --> Audio
    Menu --> Audio
    UI --> Display["Autoload DisplayManager<br/>display_manager.gd"]
    Menu --> Display
    Menu --> Save["Autoload SaveManager<br/>save_manager.gd + SaveSlotsPanel"]
    UI --> Save
    Menu --> MP["Autoload MultiplayerManager<br/>multiplayer_manager.gd + RoomCode/MultiplayerPanel"]
    Main --> MP
    Player --> MP
    UI --> MP
    MP --> Remote["RemotePlayer<br/>remote_player.gd"]
    Ambience --> Critters["Bird e Critters"]
    Spawner --> Lore["LoreSign (Cartas)<br/>lore_sign.gd + LoreLetterCatalog"]
```

## Fluxo de inicialização

1. `project.godot` define `scenes/main_menu.tscn` como cena inicial.
2. Os autoloads `Inventory`, `AudioManager`, `DisplayManager`, `SaveManager` e `MultiplayerManager` são carregados antes das cenas.
3. `main_menu.gd` monta o menu compacto (**Novo Jogo**, **Continuar** contextual quando há saves, **Multiplayer**, **Opções** e **Sair**), o painel de saves (`SaveSlotsPanel`), o painel multiplayer (`MultiplayerPanel`) e o painel unificado em abas (`SettingsTabbedPanel` com **Áudio**, **Vídeo**, **Controles** e **Créditos**).
4. Ao iniciar solo ou como Host multiplayer, o menu prepara o estado no `SaveManager` e troca para `scenes/main.tscn`. Convidados limpam a sessão de save local (`SaveManager.clear_active_session()`), entram direto em `scenes/main.tscn` pulando o `IntroSequence` e recebem o snapshot autoritativo completo do mundo enviado pelo Host.
5. A cena principal instancia o jogador, a UI de inventário e o cursor, cria ou restaura os nós de mundo via `SaveManager` (ou via `MultiplayerManager.apply_world_snapshot()` em clientes), e registra a cena no `MultiplayerManager` quando há sala ativa.

## Cena principal

`scenes/main.tscn` contém, em linhas gerais:

- `WorldTileMap`: TileMapLayer com `resources/world_tileset.tres`
- `WorldBounds`: colisões que limitam a área jogável
- `WorldObjects`: contêiner Y-sorted onde ficam jogador, recursos e floresta
- `Player`: instância de `scenes/player.tscn`
- `DeepForestBorder`: muro, pinheiros, lanternas e limite norte da floresta profunda
- `SouthBeachBorder`: praia ao sul com transição de areia, mar com ondas animadas, coqueiros, flora/conchas, mini porto caminhável com barquinho, som de ondas por proximidade e fauna costeira (`CritterCrab`, `CritterFish`, `CritterSeagull`)
- `InventoryUI`: hotbar, mochila, pausa e painéis
- `CursorDot`: cursor customizado
- `NatureAmbience`: pássaros, folhas, vento e bichinhos

Árvores, pedras e tufos de grama não ficam todos pré-colocados na cena: `world_spawner.gd` os distribui no início e agenda respawn quando um recurso é destruído.

## Sistemas

### Jogador

Arquivo principal: `scripts/player.gd`, com a cena `scenes/player.tscn`, organizado como orquestrador sobre componentes modulares:

- `scripts/player_stamina.gd` (`PlayerStamina`): consumo, atraso de regeneração, exaustão e recuperação
- `scripts/player_movement.gd` (`PlayerMovement`): física vertical de pulo, subida/equilíbrio em pedras, proteção contra sobreposição e detecção de *bonk* no sprint
- `scripts/player_tool_controller.gd` (`PlayerToolController`): troca suave de mão, renderização da mão principal e da mão esquerda (`OffHandPivot`), postura nas costas, balanço sincronizado no ar e arremesso de fidget
- `scripts/player_back_visuals.gd` (`PlayerBackVisuals`): extensão sutil (+1–2 px) animada do cachecol/capinha ao andar/correr (com e sem mochila) e mochilinha equipada nas costas sem que a capinha tampe a mochila
- `scripts/player_backpack_rummage.gd` (`PlayerBackpackRummage`): animação de agachar e mexer na mochila enquanto o inventário está aberto
- `scripts/placement_grid.gd` (`PlacementGrid`): grade verde com bordas e validação unificada de posicionamento (distância do muro, portão norte, bordas do mapa, recursos, baús, jogador local e jogadores remotos)
- `scripts/player_animator.gd` (`PlayerAnimator`): direção em 8 setores, fila de estados especiais (`BONK_FALL`, `SLEEP_FALL`, `DUST_OFF`), fidgets e ciclo idle→sentar→dormir
- `scripts/player_camera_fx.gd` (`PlayerCameraFX`): zoom, tremor de câmera, sombra dinâmica, partículas, passos e ajuste de `z_index` ao olhar para o norte

Em sessões multiplayer, apenas o jogador local permanece no grupo `"player"` (preservando câmera, HUD, prompts e áudio locais), enquanto o jogador local e os avatares remotos compartilham o grupo `"players"` (usado por `WorldSpawner` e `CritterBase`) e avatares remotos integram `"remote_players"` (bloqueando colocação de baús sobre amigos em `PlacementGrid`).

Componentes vizinhos:

- `scripts/stamina_bar.gd`: desenho da barra de stamina
- `scripts/sleep_bubble.gd`: balão visual de sono
- `resources/player_frames.tres`: frames de animação do jogador (90 linhas / 18 estados)

### Inventário e itens

Autoload: `Inventory`, em `scripts/inventory_manager.gd`, apoiado por `scripts/item_catalog.gd` (`ItemCatalog`) e `scripts/slot_ops.gd` (`SlotOps`).

- `ItemCatalog` registra todos os itens padrão (ferramentas, recursos da clareira e da praia, baú, tocha WIP, mochila e cartas)
- `SlotOps` centraliza empilhamento, espaço disponível, contagem, troca/fusão entre pilhas e serialização de slots, compartilhado entre `InventoryManager` e `WorldChest`
- Mantém 18 slots (6 de hotbar + 12 de mochila, expandidos pela `Mochila do Vigia`) e equipamentos (`off_hand`, `backpack`, etc.)
- Mantém a coleção `important_items` separada dos 18 slots, com deduplicação por `id` e suporte extensível para cartas, chaves e relíquias (`add_important_item`, `add_important_letter`, `get_important_items`)
- Emite `inventory_changed`, `selected_slot_changed`, `inventory_toggled`, `important_items_changed`, `equipment_changed`, `item_dropped` e `inventory_reset`

`scripts/item_data.gd` define o recurso `ItemData`, com nome, descrição, ícone, tipo de ferramenta, alvo válido, dano, slot de equipamento, tipo colocável e tamanho da pilha.

A apresentação fica em `scripts/inventory_ui.gd` como orquestrador sobre componentes dedicados: `HotbarHud` (`scripts/hotbar_hud.gd`), `InventoryDropBar` (`scripts/inventory_drop_bar.gd`), `InventoryCharacterTab`, `InventoryCraftingTab`, `InventoryImportantTab` (`scripts/inventory_important_tab.gd`), `InventoryObjectivesTab`, `InventorySlotButton`, `ChestModal`, `LoreReaderModal`, `LoreLocatorHud`, `ObjectiveHud`, `ObjectiveToast` (`scripts/objective_toast.gd`), `PauseMenuController`, `NowPlayingToast` e `DevMusicPanel`.

### Coleta de recursos

- `scripts/world_spawner.gd`: posiciona árvores, pedras e grama com espaçamento mínimo e respawn
- `scripts/harvestable.gd`: vida, reação ao golpe, queda e drop de árvores/pedras
- `scripts/pickup.gd`: item no chão que pode ser coletado pelo jogador
- `scripts/grass_tuft.gd`: tufo de grama interativo/visual
- `scripts/falling_leaf.gd`: folha caindo ao atingir árvore

Fluxo resumido:

```text
Jogador usa ferramenta
  -> hitbox acerta Harvestable
  -> Harvestable valida a ferramenta e recebe dano
  -> ao quebrar, gera Pickup
  -> Pickup adiciona o item ao autoload Inventory
  -> Inventory emite sinais
  -> InventoryUI atualiza hotbar e mochila
```

### Áudio

Autoload: `AudioManager`, em `scripts/audio_manager.gd`, apoiado por `scripts/audio_catalog.gd` (`AudioCatalog`) e `scripts/audio_settings_store.gd` (`AudioSettingsStore`).

Responsabilidades:

- `AudioCatalog`: catálogo central das 10 faixas de música (com `gain_db` de normalização), definição dos 6 barramentos e mapeamento de SFX/grupos
- `AudioSettingsStore`: persistência em `user://audio_settings.cfg`
- `AudioManager`: controle de reprodução, pausa, avanço, retorno, busca, modos de fila, pool de SFX com throttle anti-empilhamento (`65 ms`) e emissão de sinais

`scripts/now_playing_toast.gd` mostra a faixa atual (suprimindo reexibição repetida no modo *Selecione*). `scripts/dev_music_panel.gd` é o painel rápido de música acessível durante o jogo (`N` / `F8`). `scripts/settings_panels.gd` constrói os painéis compartilhados de música/sons, controles e créditos usados no menu e na pausa.

As músicas atuais estão em WAV e dominam o tamanho do repositório. Converter para OGG é uma melhoria futura de peso, não de arquitetura.

### Mundo, floresta e lore

- `scripts/world_layout.gd`: fonte única de verdade (`WorldLayout`) para limites jogáveis, muro norte (`NORTH_WALL_Y`), corredor do portão, limites de spawn da clareira, zona de posicionamento seguro e linhas da praia (`SAND_START_Y`, `SHORELINE_Y`)
- `scripts/deep_forest_border.gd`: constrói a borda da floresta profunda, muro, lanternas, olhos amarelos e registra os pontos e zonas de ancoragem (`get_lore_anchor_spots` / `get_lore_anchor_zones`) via grupo `lore_anchor_providers`
- `scripts/lore_letter_catalog.gd`: catálogo dos 4 poemas das cartas deixadas, restrições opcionais de zona/saída (`anchor_zone` / `anchor_center` / `anchor_max_distance`) e descrições por superfície (`chão`, `muro`, `árvore`, `pedra` e locais/recursos futuros)
- `scripts/lore_letter_spawner.gd`: distribui primeiro cartas vinculadas a zonas/saídas (como `Carta do Portão` próxima à entrada da floresta e `Carta do Último Vigia` próxima à clareira inicial acompanhada da `StarterBackpack`), mantendo todas as cartas que não são a do portão longe do muro norte (`min_wall_distance`), e depois distribui as demais pelas superfícies registradas nos grupos `lore_anchor_providers` e `lore_anchor_hosts`
- `scripts/starter_backpack.gd`: mochila interativa (`StarterBackpack`) posicionada junto à `Carta do Último Vigia` que equipa a `Mochila do Vigia` e entrega espada, picareta e machado de pedra ao inventário
- `scripts/world_chest.gd` e `scripts/chest_ui.gd`: baú colocável no mundo (`WorldChest`, `12` slots, `collision_layer = 16`) com UI própria (`ChestModal`), transferência por arraste/clique e drop completo dos itens guardados ao ser quebrado com o machado
- `scripts/player_backpack_rummage.gd`: animação de agachar e mexer na mochila enquanto o inventário está aberto com uma mochila equipada
- `scripts/lore_sign.gd`: carta interativa configurável (`setup(...)`, `attach_to_anchor(...)`, queda automática para o chão via `detach_to_ground()` se o recurso hospedeiro for destruído), com sinal `sign_read(sign_id)` que coleta a carta em `Inventory.important_items` ao ler e abre no leitor compartilhado
- `scripts/lore_reader_modal.gd`: leitor modal em pergaminho de alto contraste (`LoreReaderModal`, layer `25`) compartilhado entre cartas do mundo e releitura na aba **Importantes**, com exibição completa sem corte de versos e paginação `<` / `>` entre registros guardados
- `scripts/lore_locator_hud.gd`: indicador direcional (`LoreLocatorHud`, layer `5`) com setas ao redor do jogador apontando para cartas não lidas dentro de `detect_radius` (`165 px`)
- `scripts/nature_ambience.gd`: coordena pássaros, vento, folhas e critters
- `scripts/wind_gust.gd`: rajada de vento visual/sonora
- `scripts/bird.gd`: pássaro ambiente

Os critters seguem uma hierarquia simples:

```text
CritterBase
├── CritterButterfly
├── CritterLadybug
├── CritterRaccoon
├── CritterSquirrel
└── CritterWorm
```

Cada critter cuida do próprio movimento e comportamento. `nature_ambience.gd` é quem decide quando eles aparecem no mundo.

### Interface

Grande parte da UI é construída por código, não montada visualmente nas cenas:

- `scripts/main_menu.gd`: menu principal (com subpainéis de música/sons, vídeo/tela, controles e créditos)
- `scripts/inventory_ui.gd`: HUD, hotbar, inventário semitransparente com dimensionamento adaptativo por aba, **Você** lado a lado com os slots da **Mochila**, troca rápida com a mão esquerda (`F`), controle de drop com slider de quantidade e abas **Crafting**, **Importantes** e **Objetivos**
- `scripts/inventory_character_tab.gd`: painel **Você** (`InventoryCharacterTab`) ao lado da grade do inventário, com slots arrastáveis de **Mão Esq.**, armaduras, face/acessórios e mochila removível
- `scripts/crafting_catalog.gd` e `scripts/inventory_crafting_tab.gd`: receitas e aba **Crafting** (`Baú`, refinamento de `Gravetos` e `Tocha Simples` bloqueada como `WIP`)
- `scripts/inventory_objectives_tab.gd`: aba **Objetivos** do inventário (`InventoryObjectivesTab`) com filtros **Todos**, **Ativos**, **Fixados** e **Concluídos**, ordenação 1-clique (**Padrão**, **A–Z** com normalização de acentos, **Z–A**, **Recentes**, **Status**), cards expansíveis/recolhíveis individualmente com etapas/barra de progresso e ícone de pin para fixar/desafixar objetivos no HUD
- `scripts/lore_reader_modal.gd`: modal compartilhado de leitura/releitura em pergaminho (`LoreReaderModal`)
- `scripts/lore_locator_hud.gd`: setas de localização por proximidade para cartas não lidas (`LoreLocatorHud`)
- `scripts/pause_menu_controller.gd`: menu de pausa e subpainéis (`Sala` no multiplayer, `Música e Sons`, `Vídeo e Tela`, `Controles`, `Créditos`). Em modo multiplayer, abrir a pausa ativa `MultiplayerManager.local_menu_open` sem pausar `SceneTree`, mantendo pacotes ENet e o mundo sincronizados.
- `scripts/multiplayer_panel.gd`: painel com abas `Criar Sala` / `Entrar` / `Lobby` (no menu principal) e fábrica do subpainel `Sala` (na pausa in-game) com cópia/cola do código e controle de expulsão pelo Host.
- `scripts/display_manager.gd`: autoload de vídeo/tela (`Janela`, `Janela em Tela Cheia` e `Tela Cheia`), tamanhos predefinidos, atalho `F11` / `Alt+Enter` e persistência
- `scripts/intro_sequence.gd`: sequência de abertura (`IntroSequence`, layer `28`) executada ao entrar em `main.tscn` com animação do personagem acordando, se levantando, olhando ao redor e monólogo interno em caixa de diálogo
- `scripts/objective_hud.gd` e `scripts/objective_toast.gd`: gerenciador de objetivos (`ObjectiveHud`) + notificação superior em fila (`ObjectiveToast`). Novos objetivos e conclusões disparam um aviso temporário no topo da tela (*"Enviado para Objetivos"* / *"Objetivo concluído"*) em vez de ficarem presos no HUD; o painel superior esquerdo (`ObjectiveHud`) exibe apenas os objetivos **fixados** pelo jogador (com botão de recolher/expandir na própria barra e persistência de pin/expansão/ordenação no `SaveManager`).
- `scripts/settings_panels.gd`: fábricas compartilhadas de painéis, botões, controles de áudio, vídeo/tela, controles e créditos
- `scripts/dev_music_panel.gd`: painel rápido de música
- `scripts/now_playing_toast.gd`: aviso da faixa atual
- `scripts/cursor_dot.gd`: cursor customizado (ocultado automaticamente quando modais ou cartas estão abertos)

Isso dá flexibilidade, mas torna ajustes visuais menos óbvios para quem espera encontrar tudo no editor de cenas.

### Multiplayer Co-op

Autoload: `MultiplayerManager`, em `scripts/multiplayer_manager.gd`, com modelo **Host autoritativo** via `ENetMultiplayerPeer` (Host + até 3 convidados = máximo de 4 jogadores):

- `scripts/room_code.gd` (`RoomCode`): codificador/decodificador Base32 sem caracteres ambíguos (`XXXX-XXXX-XXXXX`, excluindo `0/O/1/I`) que empacota IPv4, porta UDP (`24565–24584`), token de 12 bits da sala e checksum de 5 bits com máscara de ofuscação.
- `scripts/remote_player.gd` (`RemotePlayer`): avatar interpolado (`CharacterBody2D`, `collision_layer = 2`, `collision_mask = 0` para interagir com `GrassTuft` sem bloquear amigos) que replica animações, direção, pulo, ferramentas nas duas mãos, golpes, `PlayerBackVisuals`, `SleepBubble` e etiqueta colorida de nome.
- **Snapshot e autoridade do mundo:** ao entrar na cena principal, o Host indexa entidades em `_net_entities` e envia um snapshot completo (`build_world_snapshot` / `apply_world_snapshot`) cobrindo árvores, pedras, grama, recursos/conchas/garrafa da praia, cartas restantes/coletadas, mochila inicial (com concessão automática de kit inicial caso o Host já tenha coletado), baús colocados e pickups.
- **Prevenção de conflitos e duplicação:**
  - **Pickups atômicos:** reivindicações (`request_claim_pickup`) passam pelo Host, que decrementa ou remove o `Pickup` antes de conceder os itens (e devolve eventual excedente ao chão se o inventário encher no intervalo).
  - **Baús com trava exclusiva:** `_chest_locks` permite apenas um jogador por vez em cada `WorldChest`, impede quebrar um baú aberto por qualquer jogador, replica alterações apenas aos demais pares e libera a trava automaticamente se o portador desconectar.
  - **Recursos e lore sincronizados:** golpes em `Harvestable`/`WorldChest`, cortes em `GrassTuft`, coleta de `BeachShell` e respawns são autorizados pelo Host; cartas e a Carta na Garrafa são compartilhadas com todos os jogadores ao serem encontradas.
  - **Proteção de saves:** apenas o Host grava o progresso em `SaveManager`; clientes têm salvamento manual e auto-save bloqueados.

## Entradas

As ações principais ficam em `project.godot`: movimento, interagir, construir, inventário, correr, pular, agachar, sentar, hotbar (`hotbar_1..6`), `music_panel` (`N` / `F8`) e `toggle_fullscreen` (`F11`). Scroll do mouse para hotbar/zoom e clique para ferramenta continuam tratados nos scripts.

Ao adicionar um controle novo, prefira criar uma ação no Input Map e documentá-la no README e no painel de controles.

## Persistência

São salvos em `user://`: configurações de áudio (`audio_settings.cfg`), configurações de vídeo/tela (`display_settings.cfg`), apelido do jogador no multiplayer (`multiplayer_settings.cfg`) e múltiplos saves de gameplay (`saves/*.json` via `SaveManager`: jogador, inventário, equipamentos, cartas, objetivos, recursos da clareira e baús colocados com seus itens; em multiplayer, apenas o Host persiste o mundo).

## Build

- Preset de exportação: Windows Desktop, em `export_presets.cfg`
- Script de build: `build.ps1`
- Saída local: `builds/GuardioesDaClareira.exe`, fora do versionamento

## Dívidas técnicas conhecidas

- UI construída por código dificulta revisão visual rápida no editor.
- Músicas ainda estão em WAV até que `ffmpeg` esteja disponível para conversão para OGG Vorbis (roteiro documentado em `docs/TECHNICAL_AUDIT.md`).
- Alguns sprites iniciais de cenário e animais ainda têm pixels semitransparentes nas bordas.

## Direção sugerida

1. Manter este mapa atualizado conforme os sistemas mudarem.
2. Rodar `tests/run_tests.gd` antes de cada commit para evitar regressões.
3. Implementar o sistema de save e a mecânica de resina/lanternas seguindo `docs/GAME_DESIGN.md`.
4. Manter a lista viva de bugs e features em [TODO.md](TODO.md), em vez de depender de memória de conversa.
5. Só reorganizar pastas quando houver ganho claro e tempo para validar todas as referências no Godot.
