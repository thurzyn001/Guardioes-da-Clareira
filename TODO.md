# TODO do Guardiões da Clareira

Lista viva de tarefas, bugs, dívidas técnicas e ideias. Marque com `[x]` quando terminar e, se possível, anote o commit que resolveu.

Prioridades:

- **P0:** quebra o jogo, impede jogar ou pode causar perda de trabalho
- **P1:** melhoria importante de qualidade, organização, gameplay ou experiência
- **P2:** ideia, polimento, acessibilidade ou feature futura

---

## Concluído recentemente (base atual sólida)

- [x] Documentação viva estruturada (`README.md`, `AGENTS.md`, `ARCHITECTURE.md`, `docs/GAME_DESIGN.md`, `docs/TECHNICAL_AUDIT.md`)
- [x] Regras obrigatórias de UI e itens registradas em `AGENTS.md` e `docs/GAME_DESIGN.md` (UI enxuta, dimensionamento adaptativo por aba e paridade visual de sprites na mão, chão e baú/inventário)
- [x] Sequência inicial de despertar com monólogo (`IntroSequence`), notificação superior em fila (`ObjectiveToast`: *"Enviado para Objetivos"* / *"Objetivo concluído"*), rastreador de objetivos fixados (`ObjectiveHud` recolhível/expansível) e aba **Objetivos** aprimorada (`InventoryObjectivesTab` com filtros `Todos`/`Ativos`/`Fixados`/`Concluídos`, ordenação `Padrão`/`A-Z`/`Z-A`/`Recentes`/`Status`, pin na tela, cards expansíveis/recolhíveis e persistência no save)
- [x] Mochila inicial (`StarterBackpack`) junto à *Carta do Último Vigia*, ferramentas iniciais (espada, picareta, machado), grama cortável com espada, seiva e gravetos de árvores
- [x] Inventário semitransparente e adaptativo com painel **Você** lado a lado na **Mochila**, slot único de **Mão Esquerda** (`off_hand`) com suporte a pilhas, troca rápida com `F`, arrastar/soltar entre equipamentos e slots, drop parcial com slider e animação de agachar e mexer na mochila (`PlayerBackpackRummage`)
- [x] Aba **Crafting** (`CraftingCatalog`) com `Baú`, refinamento de `Gravetos` e `Tocha Simples` (marcada como WIP)
- [x] Baús colocáveis (`WorldChest` + `ChestModal`) com grade verde de posicionamento válido (`PlacementGrid`) longe de muros, portão, paredes e recursos, e drop completo ao quebrar com o machado
- [x] Mochilinha visível nas costas quando equipada e extensão sutil animada da capinha/cachecol (`PlayerBackVisuals`)
- [x] Praia ao Sul (`SouthBeachBorder`): limite sul natural com transição de areia, rochedos laterais sólidos (`SeaCliffLeft`/`SeaCliffRight`), farol no alto do rochedo esquerdo com escada quebrada (WIP), ondas com ritmo variável (*swell → enrolar → subir → recuar*) + impactos fortes com spray/áudio próprio nos rochedos e canal **Mar** (`Sea`) no menu de Áudio, coqueiros (soltando folhas de palmeira)/pedras costeiras/grama praiana quebráveis, conchas coletáveis (`shell`), mini porto caminhável com barco quebrado inspecionável (WIP), reação de medo da água (*"não sei nadar"* sem *bonk*), Wilson e Carta na Garrafa em spawns aleatórios, prompts de interação em pixel art pura (`WorldKeyPrompt`) e fauna costeira equilibrada (`CritterCrab`, `CritterFish`, `CritterSeagull`)
- [x] Sistema de Saves (`SaveManager` em `user://saves/*.json` + `SaveSlotsPanel`): criar saves com nome e data/hora de criação, continuar, editar nome, deletar com confirmação, salvar manualmente pela pausa e auto-salvar ao sair, persistindo jogador, inventário, equipamentos (`off_hand`, `backpack`), cartas, objetivos, recursos e baús colocados com seus itens
- [x] Modos de exibição (`Janela`, `Janela em Tela Cheia`, `Tela Cheia`), canal de áudio `Fauna`, leitor em pergaminho (`LoreReaderModal`), setas de proximidade (`LoreLocatorHud`) e suíte automatizada de testes headless (`tests/run_tests.gd`)
- [x] Modo Multiplayer Co-op (`MultiplayerManager`, `RoomCode`, `RemotePlayer`, `MultiplayerPanel`): Host cria sala (mundo novo ou save) e convida até **3 jogadores** (máx. 4) com código `XXXX-XXXX-XXXXX` via ENet UDP (`24565–24584`), com snapshot completo do mundo, avatares remotos sincronizados, coleta atômica sem duplicação, trava exclusiva de baús (com destravamento automático em desconexão), cartas/garrafa compartilhadas, pausa local sem congelar a rede e proteção de saves para convidados

---

## Bugs e melhorias rápidas identificadas na auditoria

- [x] **P1 — Impedir respawn de `GrassTuft` em cima de `WorldChest`:** em `scripts/world_spawner.gd` (`_is_position_valid`), adicionada checagem de distância mínima contra `world_chests` e `beach_palms`.
- [x] **P1 — Dimensionamento adaptativo no `ChestModal` sem mochila:** em `scripts/chest_ui.gd` (`_refresh` / `_fit_panel`), o painel chama `_panel.reset_size()` (imediato + deferred) ao ocultar as fileiras extras `6..17`, removendo área vazia.
- [x] **P1 — Fechar inventário e baú ao clicar no backdrop escuro:** `InventoryUI` e `ChestModal` fecham ao clicar no `ColorRect` escurecido fora do painel, e o `ChestModal` exibe feedback leve auto-ocultável (`"Baú cheio!"` / `"Inventário cheio!"`) quando a transferência rápida falha.
- [x] **P1 — Eliminar avisos de vazamento no encerramento (`ObjectDB` / recursos estáticos):** `AudioManager` evita iniciar playbacks em `headless`/driver `Dummy`, limpa caches estáticos (`GrassTuft.clear_shared_caches()`, `PlayerBackVisuals.clear_shared_caches()`) e encerra com `0` avisos de `ObjectDB` e `0` recursos em uso.
- [x] **P1 — Eliminar desfoque severo / *judder* ao correr em monitores de alta taxa de atualização (144 Hz+):** habilitada a interpolação de física 2D nativa (`physics/common/physics_interpolation=true`), sincronizado `Camera2D` em `CAMERA2D_PROCESS_PHYSICS` (`process_callback = 0`) e `Tween.TWEEN_PROCESS_PHYSICS` nos golpes/reações do jogador, desativados `snap_2d_transforms_to_pixel` e `snap_2d_vertices_to_pixel` (mantendo filtro `Nearest` e `use_texture_padding` no TileSet para rolagem nativa suave em `canvas_items`), isolados os nós movidos em `_process` com `PHYSICS_INTERPOLATION_MODE_OFF` e adicionados `reset_physics_interpolation()` nos teleportes de save/multiplayer/drops.
- [ ] **P1 — Decidir visibilidade do painel rápido de música (`N` / `F8`) na build final:** definir se ele permanece como recurso oficial para jogadores ou fica restrito a modo dev/debug.
- [x] **P2 — Evitar pulso do `CursorDot` ao apertar `R`:** em `scripts/cursor_dot.gd`, `_play_click_pulse()` agora dispara apenas em clique esquerdo do mouse (via `_input`) e centraliza a checagem de bloqueio em `InventoryUI.is_cursor_ui_open()` (incluindo `is_reading_sign`).
- [ ] **P1 — Completar a persistência do estado do mundo nos saves:** `SaveManager._export_world_state()` percorre apenas filhos diretos de `WorldObjects` e não grava pickups no chão; recursos e conchas criados dentro de `SouthBeachBorder` também ficam fora do save. Ao carregar, itens dropados podem sumir e recursos costeiros podem reaparecer no estado inicial.
  - Incluir pickups no estado salvo, inclusive itens dropados pelo jogador, e restaurar cada pilha com quantidade e posição.
  - Persistir o estado dos recursos costeiros e conchas (coletado/quebrado/aguardando respawn), coordenando exportação/importação com `SouthBeachBorder` para evitar duplicação.
  - Preservar respawns pendentes da clareira ou definir uma regra explícita de respawn ao carregar; hoje o `WorldSpawner` pula a população inicial em saves com estado de mundo, mas não restaura timers pendentes.
  - Cobrir com testes: dropar item → salvar → carregar; coletar concha/quebrar recurso costeiro → salvar → carregar; destruir recurso da clareira → salvar antes do respawn → carregar.
- [ ] **P1 — Tornar o crafting transacional quando o inventário está cheio:** `CraftingCatalog.try_craft()` pode contar ingredientes equipados na Mão Esquerda como espaço liberado, consumir esses materiais e ignorar o restante retornado por `add_item()` quando a recompensa não couber.
  - Calcular o espaço da recompensa após simular o consumo real dos ingredientes, incluindo itens no `off_hand`.
  - Só confirmar a receita quando todos os ingredientes forem removidos e toda a recompensa puder ser guardada; caso contrário, cancelar sem alterar os materiais.
  - Cobrir com testes o inventário cheio com ingredientes na Mão Esquerda e ingredientes divididos entre pilhas.
- [ ] **P2 — Reduzir o custo da `PlacementGrid` enquanto o jogador segura um item colocável:** a grade recalcula as células válidas a cada quadro e repete consultas de grupos e colisões.
  - Atualizar a grade quando o jogador mudar de célula, o item equipado mudar ou objetos relevantes do mundo forem colocados/removidos.
  - Medir o custo com muitos objetos antes e depois da otimização; filtrar células por distância e limites antes de consultar grupos e física.
- [ ] **P2 — Sincronizar detalhes restantes da documentação e versão de save:** `docs/GAME_DESIGN.md` ainda cita `user://savegame.json` e falta validar `schema_version` ao ler saves (`ARCHITECTURE.md` e os rótulos `[1/10]..[10/10]` de `tests/run_tests.gd` já foram sincronizados).
  - Atualizar o caminho do save em `docs/GAME_DESIGN.md` para `user://saves/*.json`.
  - Validar `schema_version` ao ler saves e definir mensagens/fallbacks para versões desconhecidas ou antigas antes de mudar o formato.
- [ ] **P2 — Revisar contadores extras na aba Importantes:** o resumo numérico da aba **Objetivos** foi removido para manter UI enxuta; falta confirmar se o contador de cartas na aba **Importantes** deve ser mantido.

---

## Organização do código e arquitetura

- [x] **P1 — Quebrar `scripts/inventory_ui.gd`:** extraídos `HotbarHud` (`scripts/hotbar_hud.gd`), `InventoryImportantTab` (`scripts/inventory_important_tab.gd`) e `InventoryDropBar` (`scripts/inventory_drop_bar.gd`), deixando `inventory_ui.gd` como orquestrador enxuto da janela e modais.
- [x] **P1 — Modularizar `scripts/inventory_manager.gd` e remover duplicação com `world_chest.gd`:**
  - Definições de itens extraídas para `ItemCatalog` (`scripts/item_catalog.gd`).
  - Operações compartilhadas de empilhamento/troca/serialização de slots extraídas para `SlotOps` (`scripts/slot_ops.gd`), reutilizadas por `InventoryManager` e `WorldChest`.
- [x] **P1 — Centralizar constantes espaciais do mundo (`WorldLayout`):** `scripts/world_layout.gd` centraliza `NORTH_WALL_Y`, limites jogáveis, faixa do portão norte, limites de posicionamento seguro e linhas da praia, reutilizado por `deep_forest_border.gd`, `south_beach_border.gd`, `lore_letter_spawner.gd`, `objective_hud.gd`, `pickup.gd`, `world_spawner.gd` e `placement_grid.gd`.
- [ ] **P1 — Integração Contínua (GitHub Actions):** configurar workflow para rodar `godot --headless --path . --quit` e `godot --headless --audio-driver Dummy --path . --script res://tests/run_tests.gd` automaticamente em cada push/PR.
- [x] **P2 — Manter `docs/TECHNICAL_AUDIT.md` sincronizado:** inventário de assets atualizado (`59` PNGs e `66` WAVs) e novos sistemas/correções registrados.
- [ ] **P2 — Fazer commits menores e frequentes** mantendo um assunto coeso por commit.

---

## Gameplay, progressão e conteúdo

- [ ] **P1 — Destravar `Tocha Simples` (tirar de WIP) e iluminação portátil:**
  - Remover o bloqueio `wip` da receita da **Tocha Simples** no `CraftingCatalog`.
  - Adicionar iluminação real (`PointLight2D` + `CanvasModulate`) funcionando tanto na **mão principal** quanto na **Mão Esquerda (`off_hand`)**, permitindo carregar luz na mão esquerda enquanto usa ferramentas na direita.
  - Liberar a travessia do portão norte quando o jogador estiver com fonte de luz acesa (substituindo o bloqueio atual de aviso).
- [x] **P1 — Implementar sistema-base de Save (`SaveManager` em `user://saves/*.json`):**
  - Persiste posição/direção/stamina do jogador, slots do inventário, equipamentos (`off_hand`, `backpack`, etc.), cartas/itens importantes, objetivos concluídos, estado de `IntroSequence`, recursos e cartas da clareira e **baús colocados no mundo com seus itens**. A persistência de pickups, recursos costeiros e respawns pendentes segue aberta na seção de bugs acima.
  - Inclui tela de **Saves** (`SaveSlotsPanel`) com nome, data e hora de criação, **Continuar**, **Editar** nome, **Deletar** com confirmação, botão **Continuar** rápido no Menu Principal e **Salvar Jogo** + auto-save na Pausa.
- [ ] **P1 — Progressão além do muro (*O Bosque Sem Sol*):** criar trilha norte, **Santuários Apagados** para reacender com resina/seiva, tensão ambiental com os **Espreitadores da Penumbra** (olhos amarelos reativos à luz e movimento) e mais cartas de lore.
- [ ] **P1 — Expandir crafting e construções (`docs/GAME_DESIGN.md`):** implementar **Fogueira Aconchegante** (descanso rápido + save manual), **Lanterna de Vigia** (recarregável com seiva), **Poste de Lanterna** (expande zona segura usando `PlacementGrid`) e **Bancada de Pedra**.
- [ ] **P2 — Dar conteúdo aos novos slots de equipamento no painel `Você`:** criar primeiros itens equipáveis de cabeça, peito, pernas, pés, face, colar e anéis (ex.: capa reforçada, amuleto de vigia, anel de coleta) com sprites e pequenos bônus.
- [ ] **P2 — Ciclo suave dia/noite na clareira:** amanhecer, tarde dourada e noite aconchegante com vagalumes e brilho reforçado das lanternas, mantendo escuridão contínua além do muro.
- [ ] **P2 — Utilidade adicional para a Espada de Pedra:** além de cortar grama, permitir afastar obstáculos sombrios/espinhos ou afugentar ameaças leves além do muro.
- [ ] **P2 — Suporte completo a Gamepad / Controle:** mapear analógicos, botões e dicas dinâmicas de controle (`[R]` vs `[A]`, `[F]` vs `[Y]`) nos prompts de mundo e menus.
- [ ] **P2 — Refino de movimentação (*coyote time* e *jump buffer* de `0,1 s`):** tornar pulos entre pedras e bordas ainda mais responsivos.
- [ ] **P2 — Evolução do Multiplayer Co-op:** adicionar chat rápido/emotes entre jogadores, opção de NAT traversal / relay (UPnP ou servidor relay para conexões internet sem VPN/port-forward) e persistência individual opcional do inventário de cada convidado por sala.

---

## Arte, áudio e performance

- [ ] **P1 — Converter músicas de WAV para OGG Vorbis:** os `53` WAVs ocupam `26,4 MB` (`99,5%` de `assets/`); converter `track_01..10.wav` para `.ogg` com `ffmpeg` (comando em `docs/TECHNICAL_AUDIT.md`) reduz ~`20 MB` do repositório e da build.
- [ ] **P1 — Definir nome oficial do protagonista e capa:** nome do jogo definido como **Guardiões da Clareira**; escolher nome do protagonista (`Téo`, `Lino`, `Noa`, etc. em `docs/GAME_DESIGN.md`) e criar arte final de capa/ícone.
- [ ] **P2 — Camadas completas no ícone Windows (`assets/icon.ico`):** incluir `64×64` e `128×128` para eliminar avisos de exportação do Windows Desktop.
- [ ] **P2 — Refino de pixel art:**
  - Revisar sprites antigos (`tree.png`, `rock.png`, `deep_pine.png`, animais e `player_sheet.png`) quanto a pixels semitransparentes residuais nas bordas.
  - Opcionalmente adicionar quadros extras em `idle_up*` (`[0,1,0,0]`) e `action_*` não-sul (`[0,1,0]`).
- [ ] **P2 — Object pooling de `FallingLeaf` e `Pickup`:** reutilizar nós frequentes em sessões longas para reduzir alocações.
- [ ] **P2 — Opções de acessibilidade:** chave de *Screen Shake*, ajuste de escala da UI (`100%` / `125%`) e indicadores visuais sutis de áudio ambiente.

---

## Lançamento e distribuição

- [ ] **P1 — Escolher e adicionar arquivo `LICENSE` definitivo** para o código e para os assets (opções descritas em `docs/GAME_DESIGN.md`).
- [ ] **P1 — Validar build Windows atualizada (`.\build.ps1`)** e fazer uma rodada de playtest com outras pessoas para coletar feedback real de controles, ritmo e legibilidade.
- [ ] **P2 — Publicar primeira demo jogável (GitHub Releases / itch.io)** usando a tagline e checklist de mídia em `docs/GAME_DESIGN.md`.

---

## Ideias soltas

- [ ] Anotar aqui qualquer ideia nova antes de implementar, para não interromper a tarefa atual
