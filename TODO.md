# TODO do ProjetoSemNome

Lista viva de tarefas, bugs, dívidas técnicas e ideias. Marque com `[x]` quando terminar e, se possível, anote o commit que resolveu.

Prioridades:

- **P0:** quebra o jogo, impede jogar ou pode causar perda de trabalho
- **P1:** melhoria importante de qualidade, organização, gameplay ou experiência
- **P2:** ideia, polimento, acessibilidade ou feature futura

---

## Concluído recentemente (base atual sólida)

- [x] Documentação viva estruturada (`README.md`, `AGENTS.md`, `ARCHITECTURE.md`, `docs/GAME_DESIGN.md`, `docs/TECHNICAL_AUDIT.md`)
- [x] Regras obrigatórias de UI e itens registradas em `AGENTS.md` e `docs/GAME_DESIGN.md` (UI enxuta, dimensionamento adaptativo por aba e paridade visual de sprites na mão, chão e baú/inventário)
- [x] Sequência inicial de despertar com monólogo (`IntroSequence`) e rastreador dinâmico de objetivos (`ObjectiveHud`) com auto-ocultação após conclusão e histórico na aba **Objetivos** (`Ativos` / `Concluídos` / `Todos`)
- [x] Mochila inicial (`StarterBackpack`) junto à *Carta do Último Vigia*, ferramentas iniciais (espada, picareta, machado), grama cortável com espada, seiva e gravetos de árvores
- [x] Inventário semitransparente e adaptativo com painel **Você** lado a lado na **Mochila**, slot único de **Mão Esquerda** (`off_hand`) com suporte a pilhas, troca rápida com `F`, arrastar/soltar entre equipamentos e slots, drop parcial com slider e animação de agachar e mexer na mochila (`PlayerBackpackRummage`)
- [x] Aba **Crafting** (`CraftingCatalog`) com `Baú`, refinamento de `Gravetos` e `Tocha Simples` (marcada como WIP)
- [x] Baús colocáveis (`WorldChest` + `ChestModal`) com grade verde de posicionamento válido (`PlacementGrid`) longe de muros, portão, paredes e recursos, e drop completo ao quebrar com o machado
- [x] Mochilinha visível nas costas quando equipada e extensão sutil animada da capinha/cachecol (`PlayerBackVisuals`)
- [x] Praia ao Sul (`SouthBeachBorder`): limite sul natural com transição de areia, rochedos laterais sólidos (`SeaCliffLeft`/`SeaCliffRight`), farol no alto do rochedo esquerdo com escada quebrada (WIP), ondas com ritmo variável (*swell → enrolar → subir → recuar*) + impactos fortes com spray/áudio próprio nos rochedos e canal **Mar** (`Sea`) no menu de Áudio, coqueiros (soltando folhas de palmeira)/pedras costeiras/grama praiana quebráveis, conchas coletáveis (`shell`), mini porto caminhável com barco quebrado inspecionável (WIP), reação de medo da água (*"não sei nadar"* sem *bonk*), Wilson e Carta na Garrafa em spawns aleatórios, prompts de interação em pixel art pura (`WorldKeyPrompt`) e fauna costeira equilibrada (`CritterCrab`, `CritterFish`, `CritterSeagull`)
- [x] Sistema de Saves (`SaveManager` em `user://saves/*.json` + `SaveSlotsPanel`): criar saves com nome e data/hora de criação, continuar, editar nome, deletar com confirmação, salvar manualmente pela pausa e auto-salvar ao sair, persistindo jogador, inventário, equipamentos (`off_hand`, `backpack`), cartas, objetivos, recursos e baús colocados com seus itens
- [x] Modos de exibição (`Janela`, `Janela em Tela Cheia`, `Tela Cheia`), canal de áudio `Fauna`, leitor em pergaminho (`LoreReaderModal`), setas de proximidade (`LoreLocatorHud`) e suíte automatizada de testes headless (`tests/run_tests.gd`)

---

## Bugs e melhorias rápidas identificadas na auditoria

- [x] **P1 — Impedir respawn de `GrassTuft` em cima de `WorldChest`:** em `scripts/world_spawner.gd` (`_is_position_valid`), adicionada checagem de distância mínima contra `world_chests` e `beach_palms`.
- [ ] **P1 — Dimensionamento adaptativo no `ChestModal` sem mochila:** em `scripts/chest_ui.gd` (`_refresh`), ao ocultar as fileiras `6..17` quando o jogador está sem mochila equipada, chamar `_panel.reset_size()` (imediato + deferred) para cumprir a regra de dimensionamento adaptativo sem área vazia.
- [ ] **P1 — Fechar inventário e baú ao clicar no backdrop escuro:** permitir fechar `InventoryUI` e `ChestModal` clicando fora do painel (no `ColorRect` de fundo), além de `Esc` / `E` / `X`, e exibir feedback leve quando a transferência rápida falhar por inventário/baú cheio.
- [ ] **P1 — Eliminar avisos de vazamento no encerramento (`ObjectDB` / recursos estáticos):** investigar os `4` objetos `AudioStreamWAV`/`AudioStreamPlaybackWAV` restantes ao encerrar `AudioManager` e limpar caches estáticos (`GrassTuft._shared_frames`, `PlayerBackVisuals`) no shutdown para sair com `0` warnings no Godot.
- [ ] **P1 — Decidir visibilidade do painel rápido de música (`N` / `F8`) na build final:** definir se ele permanece como recurso oficial para jogadores ou fica restrito a modo dev/debug.
- [ ] **P2 — Evitar pulso do `CursorDot` ao apertar `R`:** em `scripts/cursor_dot.gd`, disparar `_play_click_pulse()` apenas no clique do mouse (e não na tecla `R` de `interact`) e reutilizar `is_cursor_ui_open()` sem checagem duplicada de `is_reading_sign`.

---

## Organização do código e arquitetura

- [ ] **P1 — Quebrar `scripts/inventory_ui.gd` (`1.096` linhas — maior arquivo do repo):** extrair a aba **Importantes** (`InventoryImportantTab`), a **Hotbar** (`HotbarHud`) e o gerenciador de drop para componentes menores, deixando `inventory_ui.gd` apenas como orquestrador da janela e modais.
- [ ] **P1 — Modularizar `scripts/inventory_manager.gd` (`715` linhas) e remover duplicação com `world_chest.gd`:**
  - Extrair definições de itens para um `ItemCatalog` dedicado (seguindo o padrão de `AudioCatalog`, `CraftingCatalog` e `LoreLetterCatalog`).
  - Extrair utilitário compartilhado de empilhamento/troca de slots (`SlotOps`) reutilizado por `InventoryManager` e `WorldChest` (hoje há 4 implementações quase idênticas de merge/swap).
- [ ] **P1 — Centralizar constantes espaciais do mundo (`WorldBounds` / `WALL_Y` / corredor do portão):** hoje `-454.0`, limites `±444..474` e a faixa do portão norte estão replicados em `deep_forest_border.gd`, `lore_letter_spawner.gd`, `objective_hud.gd`, `pickup.gd`, `world_spawner.gd` e `placement_grid.gd`; concentrar em um único módulo `WorldLayout` / `WorldConfig`.
- [ ] **P1 — Integração Contínua (GitHub Actions):** configurar workflow para rodar `godot --headless --path . --quit` e `godot --headless --audio-driver Dummy --path . --script res://tests/run_tests.gd` automaticamente em cada push/PR.
- [ ] **P2 — Manter `docs/TECHNICAL_AUDIT.md` sincronizado:** atualizar o inventário de assets (agora `40` PNGs) e documentar os novos sistemas (`WorldChest`, `PlacementGrid`, `IntroSequence`, `PlayerBackVisuals`).
- [ ] **P2 — Fazer commits menores e frequentes** mantendo um assunto coeso por commit.

---

## Gameplay, progressão e conteúdo

- [ ] **P1 — Destravar `Tocha Simples` (tirar de WIP) e iluminação portátil:**
  - Remover o bloqueio `wip` da receita da **Tocha Simples** no `CraftingCatalog`.
  - Adicionar iluminação real (`PointLight2D` + `CanvasModulate`) funcionando tanto na **mão principal** quanto na **Mão Esquerda (`off_hand`)**, permitindo carregar luz na mão esquerda enquanto usa ferramentas na direita.
  - Liberar a travessia do portão norte quando o jogador estiver com fonte de luz acesa (substituindo o bloqueio atual de aviso).
- [x] **P1 — Implementar sistema de Save (`SaveManager` em `user://saves/*.json`):**
  - Persiste posição/direção/stamina do jogador, slots do inventário, equipamentos (`off_hand`, `backpack`, etc.), cartas/itens importantes, objetivos concluídos, estado de `IntroSequence`, recursos/cartas/mochila restantes e **baús colocados no mundo com seus itens**.
  - Inclui tela de **Saves** (`SaveSlotsPanel`) com nome, data e hora de criação, **Continuar**, **Editar** nome, **Deletar** com confirmação, botão **Continuar** rápido no Menu Principal e **Salvar Jogo** + auto-save na Pausa.
- [ ] **P1 — Progressão além do muro (*O Bosque Sem Sol*):** criar trilha norte, **Santuários Apagados** para reacender com resina/seiva, tensão ambiental com os **Espreitadores da Penumbra** (olhos amarelos reativos à luz e movimento) e mais cartas de lore.
- [ ] **P1 — Expandir crafting e construções (`docs/GAME_DESIGN.md`):** implementar **Fogueira Aconchegante** (descanso rápido + save manual), **Lanterna de Vigia** (recarregável com seiva), **Poste de Lanterna** (expande zona segura usando `PlacementGrid`) e **Bancada de Pedra**.
- [ ] **P2 — Dar conteúdo aos novos slots de equipamento no painel `Você`:** criar primeiros itens equipáveis de cabeça, peito, pernas, pés, face, colar e anéis (ex.: capa reforçada, amuleto de vigia, anel de coleta) com sprites e pequenos bônus.
- [ ] **P2 — Ciclo suave dia/noite na clareira:** amanhecer, tarde dourada e noite aconchegante com vagalumes e brilho reforçado das lanternas, mantendo escuridão contínua além do muro.
- [ ] **P2 — Utilidade adicional para a Espada de Pedra:** além de cortar grama, permitir afastar obstáculos sombrios/espinhos ou afugentar ameaças leves além do muro.
- [ ] **P2 — Suporte completo a Gamepad / Controle:** mapear analógicos, botões e dicas dinâmicas de controle (`[R]` vs `[A]`, `[F]` vs `[Y]`) nos prompts de mundo e menus.
- [ ] **P2 — Refino de movimentação (*coyote time* e *jump buffer* de `0,1 s`):** tornar pulos entre pedras e bordas ainda mais responsivos.

---

## Arte, áudio e performance

- [ ] **P1 — Converter músicas de WAV para OGG Vorbis:** os `53` WAVs ocupam `26,4 MB` (`99,5%` de `assets/`); converter `track_01..10.wav` para `.ogg` com `ffmpeg` (comando em `docs/TECHNICAL_AUDIT.md`) reduz ~`20 MB` do repositório e da build.
- [ ] **P1 — Definir nome oficial do jogo e do protagonista:** escolher entre as propostas em `docs/GAME_DESIGN.md` e criar arte final de capa/ícone.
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
