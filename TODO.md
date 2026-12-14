# TODO do ProjetoSemNome

Lista viva de tarefas, bugs e ideias. Marque com `[x]` quando terminar e, se possível, anote o commit que resolveu.

Prioridades:

- **P0:** quebra o jogo, impede jogar ou pode causar perda de trabalho
- **P1:** melhoria importante de qualidade, organização ou experiência
- **P2:** ideia, polimento ou feature futura

## Agora

- [x] Criar `README.md` com visão do jogo, controles e instruções para rodar/buildar
- [x] Criar `AGENTS.md` com regras para colaboradores e agentes de IA
- [x] Criar `ARCHITECTURE.md` com o mapa dos sistemas atuais
- [ ] Revisar os documentos atualizados e dar push nos commits desta rodada
- [x] Listar os bugs conhecidos, um por item, com passos para reproduzir (`docs/TECHNICAL_AUDIT.md`)
- [x] Testar o fluxo completo: menu → jogo → coletar recurso → inventário → pausa → voltar ao menu (coberto em `tests/run_tests.gd`)
- [x] Confirmar estado do repositório Git (nenhum arquivo solto fora do versionamento além de `.godot/`, `builds/` e `.github/` ignorados; avaliar futuramente versionar releases via GitHub Releases)

## Bugs e correções

- [x] Catalogar bugs de animação do personagem por direção e estado (`docs/TECHNICAL_AUDIT.md`)
  - [x] Andar e correr
  - [x] Agachar
  - [x] Pular e cair
  - [x] Usar espada, picareta e machado (corrigido soft-lock de re-disparo e dessincronia no pulo)
  - [x] Sentar, dormir e acordar (corrigido `z_index` de bolha/respiração para o norte)
  - [x] Fidgets e estados especiais (corrigido fidget mantido no `bonk` e flip do `teeter`)
- [x] Revisar colisão do jogador com árvores, pedras e limites do mundo (corrigida zona morta de subida em pedras e altura dos cantos de `WorldBounds`)
- [x] Revisar respawn de árvores e pedras para não nascer em lugar inválido (timer pausável, checagem física, proteção de placas de lore e filtro de FX)
- [x] Conferir se drops sempre podem ser coletados e empilhados (corrigida duplicação em coleta parcial, clamp de borda e aviso de inventário cheio)
- [x] Testar inventário cheio, troca de slots e arrastar itens (drag preview ajustado para `16×16` nearest + feedback na hotbar)
- [x] Testar pausa, menu de música e configurações com teclado e mouse (navegação por foco, `Esc` prioritário e `CursorDot` visível sobre modais)
- [ ] Decidir se o painel rápido de música (`N` / `F8`) continua acessível na build final de lançamento

## Organização do código

- [x] Quebrar `scripts/player.gd` em componentes menores (`PlayerStamina`, `PlayerMovement`, `PlayerToolController`, `PlayerAnimator`, `PlayerCameraFX`)
  - [x] Separar movimento e pulo
  - [x] Separar stamina
  - [x] Separar uso de ferramenta
  - [x] Separar animações e estados especiais
  - [x] Separar câmera e efeitos
- [x] Separar catálogo de faixas, reprodução e persistência em `scripts/audio_manager.gd` (`AudioCatalog` e `AudioSettingsStore`)
- [x] Separar HUD, inventário e pausa em `scripts/inventory_ui.gd` (`PauseMenuController` e `ObjectiveHud`)
- [x] Padronizar comentários e nomes nos módulos refatorados sem quebrar referências existentes
- [x] Criar testes automatizados para regras de inventário, regressões de jogador e fluxo completo (`tests/run_tests.gd`)
- [ ] Fazer commits menores e mais frequentes daqui em diante

## Arte e sprites

- [ ] Definir nome oficial do jogo (3 propostas em `docs/GAME_DESIGN.md`)
- [ ] Definir nome oficial do personagem principal (3 propostas em `docs/GAME_DESIGN.md`)
- [ ] Revisar frames manuais de `idle_up*` (`[0,1,0,0]`) e `action_*` não-sul (`[0,1,0]`) em `assets/sprites/player_sheet.png` caso queira quadros extras
- [ ] Revisar sprites antigos de árvores, pedras, grama e animais quanto a pixels semitransparentes nas bordas
- [x] Conferir consistência de paleta, contorno e escala em pixel art (`docs/TECHNICAL_AUDIT.md`)
- [x] Registrar origem e licença atual de cada asset do repositório (`docs/TECHNICAL_AUDIT.md`)
- [ ] Criar arte de capa/ícone final quando o nome do jogo for definido

## Áudio

- [ ] Converter músicas de WAV para OGG para reduzir o tamanho do repositório (requer `ffmpeg`; comando pronto em `docs/TECHNICAL_AUDIT.md`)
- [x] Revisar volume e loop das 10 faixas de música (normalização de `gain_db` em `AudioCatalog` + loop validado; suprimido toast repetido em *Selecione*)
- [x] Revisar sons ambientes e efeitos repetitivos (corrigido loop de `wind_grass.wav`, duração QOA de `lantern_buzz.wav` e throttle de `65 ms` no pool)
- [x] Confirmar origem e licença de músicas e efeitos sonoros (`docs/TECHNICAL_AUDIT.md`)

## Gameplay e lore

- [x] Escrever a premissa oficial do jogo em um parágrafo (`docs/GAME_DESIGN.md`)
- [x] Definir o que existe além do muro de pedra (`docs/GAME_DESIGN.md`)
- [x] Definir o papel das lanternas e da luz na gameplay (`docs/GAME_DESIGN.md`)
- [x] Criar objetivo inicial claro para o jogador (`ObjectiveHud` — *Primeiros Passos*)
- [x] Expandir fragmentos de lore pela clareira (`4` cartas em formato de poema via `LoreLetterCatalog` + spawn aleatório extensível em `LoreLetterSpawner` no chão, muro, árvores, pedras e locais/recursos futuros, com `Carta do Portão` vinculada à zona da entrada norte)
- [x] Melhorar leitura, arquivo e localização das cartas (`LoreReaderModal` em pergaminho legível, seção **Importantes** no inventário para guardar e reler cartas/itens-chave e setas de proximidade via `LoreLocatorHud`)
- [x] Decidir sobre ciclo dia/noite (`docs/GAME_DESIGN.md`: ciclo suave dentro da clareira, escuridão contínua além do muro)
- [x] Decidir sobre inimigos vs tensão ambiental (`docs/GAME_DESIGN.md`: foco em furtividade/luz e tensão ambiental)
- [x] Planejar sistema de save do progresso (`docs/GAME_DESIGN.md`: schema JSON `user://savegame.json`)
- [x] Planejar novas ferramentas, recursos e construções (`docs/GAME_DESIGN.md`: resina, tocha, lanterna portátil, fogueira, poste e bancada)

## Polimento e lançamento

- [x] Testar e ajustar suporte a múltiplas resoluções e proporções (`aspect="expand"`, mínimo `640×360` e painéis validados em 7 resoluções)
- [x] Adicionar modos de tela e aba de Vídeo (`DisplayManager` + aba **Vídeo e Tela** no menu e pausa com **Janela Redimensionável**, **Janela em Tela Cheia**, **Tela Cheia**, presets, tamanho personalizado e `F11` / `Alt+Enter`)
- [x] Testar build Windows gerada por `build.ps1` (`builds/ProjetoSemNome.exe`)
- [x] Adicionar tela de créditos (no Menu Principal e na Pausa via `SettingsPanels.create_credits_panel`)
- [ ] Escolher e adicionar arquivo `LICENSE` definitivo do código e dos assets (opções descritas em `docs/GAME_DESIGN.md`)
- [x] Preparar texto e checklist de mídia da página do projeto (`docs/GAME_DESIGN.md`)
- [ ] Fazer uma build jogável para outras pessoas testarem e anotar o feedback

## Próximas melhorias técnicas e de gameplay

- [ ] **P1 — Implementar `SaveManager` (`user://savegame.json`):** persistir posição, estamina, inventário, placas lidas e recursos colhíveis, adicionando botão *Continuar* no menu principal.
- [ ] **P1 — Ciclo de resina e exploração além do muro:** adicionar drop de *Resina de Pinheiro*, sistema de crafting básico (Fogueira, Tocha, Lanterna de Vigia), iluminação `PointLight2D`/`CanvasModulate` e progressão ao norte.
- [ ] **P1 — Conversão de trilhas musicais para OGG Vorbis:** instalar `ffmpeg`, converter `track_01..10.wav` para `.ogg`, atualizar `AudioCatalog` e reduzir ~20 MB do repositório.
- [ ] **P1 — Suporte completo a Gamepad / Controle:** mapear analógico esquerdo/direito no `Input Map`, ajustar deadzones e exibir dicas dinâmicas de botões (`[F]` vs `[A]`).
- [ ] **P1 — Integração Contínua (GitHub Actions):** configurar workflow para rodar `godot --headless --audio-driver Dummy --path . --script res://tests/run_tests.gd` em todo PR.
- [ ] **P2 — Coyote time e jump buffer (`0.1 s`):** suavizar sequência de pulos entre pedras e bordas para resposta ainda mais responsiva.
- [ ] **P2 — Object pooling de `FallingLeaf` e `Pickup`:** reutilizar nós frequentes de partículas/folhas para evitar alocações contínuas em sessões longas.
- [ ] **P2 — Opções de acessibilidade:** adicionar no painel de configurações chave de *Screen Shake*, ajuste de escala da UI (`100%` / `125%`) e indicadores visuais sutis de áudio ambiente.
- [ ] **P2 — Refino de pixel art e contorno:** remover pixels semitransparentes residuais de `tree.png`, `rock.png`, `player_sheet.png` e animais para contorno binário uniforme em `480×270`.
- [ ] **P2 — Confirmação em ações destrutivas:** adicionar diálogo leve ao clicar em *Menu Principal* ou *Sair do Jogo* quando houver mudanças ainda não salvas.
- [ ] **P2 — Camadas completas no ícone Windows (`assets/icon.ico`):** incluir tamanhos `64×64` e `128×128` no `.ico` para eliminar os avisos de exportação do Windows Desktop.

## Ideias soltas

- [ ] Anotar aqui qualquer ideia nova antes de implementar, para não interromper a tarefa atual
