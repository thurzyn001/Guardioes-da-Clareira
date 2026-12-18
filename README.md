# Guardiões da Clareira

Protótipo de jogo 2D aconchegante e misterioso em pixel art feito em **Godot 4.8**. Você desperta sem memórias em uma clareira tranquila entre uma floresta murada e escura ao norte — onde olhos amarelos vigiam além das lanternas — e uma praia viva ao sul com ondas, rochedos, um farol abandonado e um barco quebrado. Explore, colete recursos, fabrique itens, organize baús e junte pistas através das cartas deixadas pelo local.

> **Guardiões da Clareira** é o título adotado para o projeto (o nome oficial do protagonista ainda está em aberto).

## Sobre o jogo

Você controla um pequeno personagem de cabelo azul despertando em uma clareira cercada por pinheiros ao norte e por uma praia de águas vivas ao sul. Durante a calmaria, dá para coletar madeira, gravetos, seiva, pedras e conchas, fabricar baús e suprimentos, ouvir música, observar os animais e descansar. Mas as cartas deixadas pela clareira e na garrafa da praia contam outra história: olhos amarelos vigiam na escuridão além do muro, e ninguém deveria cruzar a fronteira sem levar uma luz.

## O que já existe

- Movimentação top-down com corrida, agachamento, pulo, sentar e dormir
- Stamina consumida por ações e corrida
- Ferramentas iniciais (espada, picareta e machado de pedra) guardadas em uma mochila deixada junto à *Carta do Último Vigia* na clareira (o jogador começa de mãos vazias)
- Árvores (madeira, seiva e gravetos), pedras e tufos de grama (cortáveis com a espada) coletáveis, com respawn automático
- Inventário adaptativo e semitransparente com hotbar de 6 slots, painel **Você** lado a lado com os slots da **Mochila** (slot de **Mão Esquerda** com suporte a pilhas e troca rápida com `F`, arrastar e soltar entre equipamentos e inventário, mochila removível reduzindo para 1 fileira, dropar itens com slider de quantidade e animação do personagem agachando e mexendo na mochila), além das abas **Crafting** (Baú, refinamento de Gravetos e Tocha Simples marcada como WIP), **Importantes** e **Objetivos** (com filtros **Todos** / **Ativos** / **Fixados** / **Concluídos**, ordenação 1-clique por **Padrão**, **A–Z**, **Z–A**, **Recentes** e **Status**, cards expansíveis/recolhíveis com barra de progresso e botão para **fixar/desafixar** na tela; novos objetivos e conclusões são anunciados em uma notificação no topo da tela *"Enviado para Objetivos"* sem poluir o HUD)
- Baús colocáveis no mundo (`WorldChest`) com grade verde de posicionamento válido (`PlacementGrid` longe de muros, portão, paredes e recursos), interface própria de armazenamento (`ChestModal`) e drop completo do baú + itens guardados ao quebrar com o machado
- Todos os itens exibem sprite na mão principal, na mão esquerda (`off_hand`), no chão e em baús/inventário, além da mochilinha equipada nas costas e do cachecol/capinha animado ao andar e correr
- Itens coletáveis no chão e empilhamento de recursos
- Mundo povoado por pássaros, esquilos, guaxinins, borboletas, joaninhas e minhocas
- Sequência inicial ao clicar em **Iniciar**: o personagem acorda na relva, levanta e reflete sobre onde está e o que aconteceu
- Floresta profunda ao norte (muro de pedra, lanternas, 4 cartas poéticas com a *Carta do Portão* junto à entrada norte, leitor em pergaminho, setas de localização e objetivos dinâmicos) e **praia ao sul** (`SouthBeachBorder`) com transição de grama para areia, **rochedos laterais** (`SeaCliffLeft`/`SeaCliffRight`), **farol** no alto do rochedo esquerdo com **escada quebrada** inspecionável (conserto futuro WIP), ondas com ritmo irregular e ciclo completo (*formar → enrolar → subir na areia → recuar*) + impactos mais fortes com spray e áudio exclusivo nos rochedos (controláveis pelo canal dedicado **Mar** no menu de Áudio), coqueiros (com folhas de palmeira caindo)/pedras costeiras/capim-da-praia quebráveis, conchas coletáveis (`shell`), **mini porto de madeira** caminhável com **barco quebrado** inspecionável (conserto futuro WIP), reação de medo da água (*"eu não sei nadar!"*), easter egg do **Wilson** e **Carta na Garrafa** de um náufrago em posições aleatórias, prompts de interação em pixel art pura (`WorldKeyPrompt`) e fauna costeira (**caranguejos**, **peixinhos** e **gaivotas**)
- Player de música com 10 faixas, modos de reprodução, normalização de volume e painel de sons
- Sons ambientes e efeitos sonoros com controle anti-empilhamento
- Menu principal compacto (**Novo Jogo**, **Continuar** visível apenas quando existem saves para listar/selecionar/editar/deletar com data e hora de criação, **Multiplayer**, **Opções** e **Sair**) e pausa compacta (com **Salvar Jogo** manual e salvamento automático ao sair; em multiplayer, pausa local sem congelar a sala e subpainel **Sala**), com **Áudio**, **Vídeo**, **Controles** e **Créditos** unificados em um painel com abas no estilo do inventário
- **Modo Multiplayer Co-op (até 4 jogadores):** o Host cria uma sala (com novo mundo ou save existente) e gera um **código de convite** (`XXXX-XXXX-XXXXX`) copiável para convidar até **3 amigos** via ENet UDP (`24565–24584`). Sincroniza jogadores remotos (movimento, animações, ferramentas, mochila e balão de sono), recursos da clareira e praia, coleta atômica sem duplicação de itens, baús com trava exclusiva para quem está usando (destravamento automático em desconexão), descoberta compartilhada de cartas/garrafa e proteção de saves locais para convidados
- Três modos de exibição (**Janela**, **Janela em Tela Cheia** e **Tela Cheia**) com seleção de tamanhos predefinidos, persistência e interpolação de física 2D nativa para rolagem nítida e fluida em monitores de `60 Hz`, `120 Hz`, `144 Hz` ou mais
- Escalonamento responsivo (`expand`, mínimo `640×360`) e exportação para Windows
- Suíte automatizada de testes headless (`tests/run_tests.gd`)

## Controles

| Tecla | Ação |
| --- | --- |
| WASD ou setas | Mover |
| Ctrl (segurar) | Correr, gastando stamina |
| Espaço | Pular ou subir em pedras |
| C ou Shift | Agachar |
| X | Sentar e recuperar stamina |
| Clique esquerdo | Usar ferramenta ou colocar item na grade verde |
| R ou clique | Interagir (cartas, baú, mochila) |
| F | Trocar item da hotbar com a mão esquerda |
| 1–6 ou scroll | Trocar slot da hotbar |
| Ctrl + scroll | Zoom da câmera |
| E ou Tab | Abrir ou fechar o inventário |
| Arrastar ou clicar | Mover itens no inventário |
| N ou F8 | Menu rápido de música |
| F11 ou Alt+Enter | Alternar tela cheia / janela |
| Esc | Pausar ou voltar |

## Como rodar

### Requisitos

- Godot **4.8** (o projeto usa GL Compatibility)
- Git, para clonar o repositório

### Passo a passo

```bash
git clone https://github.com/thurzyn001/Guardioes-da-Clareira.git
cd Guardioes-da-Clareira
```

No Windows, é só dar dois cliques em **`abrir-godot.bat`** na raiz do projeto: ele encontra o Godot 4.8 instalado via winget e abre o editor já com o projeto. Depois pressione **F5** para jogar.

Alternativamente, abra a pasta no Godot 4.8 manualmente, ou rode pela linha de comando:

```bash
godot --path .
```

A cena inicial é `scenes/main_menu.tscn`.

### Multiplayer Co-op (Host + até 3 convidados)

1. O **Host** abre **Multiplayer → Criar Sala**, escolhe seu nome e seleciona um mundo novo ou save existente, clicando em **Criar Sala**.
2. Copie o **código de convite** (`XXXX-XXXX-XXXXX`) no lobby (ou a qualquer momento durante o jogo em **Esc → Sala**) e envie para até **3 amigos**.
3. Os convidados abrem **Multiplayer → Entrar**, colam o código e entram no lobby; o Host clica em **Iniciar** (novos jogadores também podem entrar com a partida já em andamento).
4. Funciona diretamente na mesma máquina, em rede local (**LAN**) ou via VPN virtual (como Radmin VPN, ZeroTier ou Tailscale). Para conexões diretas pela internet sem VPN, encaminhe a porta UDP `24565` (faixa automática `24565–24584`) no roteador do Host.

### Testes automatizados

Para rodar a suíte headless de testes unitários, regressões e fluxo ponta a ponta:

```bash
godot --headless --audio-driver Dummy --path . --script res://tests/run_tests.gd
```

## Build para Windows

No Windows, o script `build.ps1` procura o Godot 4.8, baixa os templates de exportação se necessário, exporta o jogo e cria um atalho na Área de Trabalho:

```powershell
.\build.ps1
```

O executável é gerado em `builds/GuardioesDaClareira.exe`. A pasta `builds/` não é versionada.

## Estrutura do projeto

```text
assets/      Sprites, fontes e áudio
resources/   TileSet do mundo e frames do jogador
scenes/      Cenas do menu, mundo, jogador e objetos
scripts/     Lógica do jogo em GDScript
project.godot
build.ps1    Build para Windows
abrir-godot.bat  Abre o editor do Godot com dois cliques (Windows)
```

Para entender como os sistemas se conectam, veja [ARCHITECTURE.md](ARCHITECTURE.md). A auditoria técnica de bugs, animações e assets fica em [docs/TECHNICAL_AUDIT.md](docs/TECHNICAL_AUDIT.md), e o design/roadmap de lore e mecânicas futuras em [docs/GAME_DESIGN.md](docs/GAME_DESIGN.md). Para contribuir com ajuda de agentes de IA, veja [AGENTS.md](AGENTS.md). As tarefas e ideias atuais ficam em [TODO.md](TODO.md).

## Estado do projeto

Este é um protótipo em desenvolvimento ativo. Ainda há bugs, animações e sprites para melhorar, além de features e lore para expandir. O jogo já conta com modo multiplayer co-op para até 4 jogadores por código de sala, sistema de saves nomeados em `user://saves/` (persistindo jogador, inventário, equipamentos, cartas, objetivos e baús colocados no mundo), além da persistência das configurações de áudio, vídeo/tela e apelido multiplayer.

## Créditos

Projeto de Arthur, feito como experimento de desenvolvimento de jogos com Godot.

Este projeto é desenvolvido com ajuda de IAs, e toda IA que contribui é creditada aqui e nos commits que ela ajuda a fazer:

- **Gemini** (Google) — vibecoding do protótipo inicial: gameplay, sistemas, arte, áudio e lore.
- **Nico / Muse** (Meta) — auditoria do repositório, documentação (`README.md`, `AGENTS.md`, `ARCHITECTURE.md` e `TODO.md`) e sprites das ferramentas de pedra em pixel art 16x16.
- **Antigravity** (Google DeepMind) — auditoria técnica, correções de bugs, modularização de `Player`/`AudioManager`/`PauseMenuController`, expansão de lore e objetivo inicial, suporte multi-resolução, tela de créditos e suíte de testes headless.
- **Codex** (OpenAI) — auditoria do projeto e atualização do `TODO.md` com problemas encontrados e sugestões de correção.

Quando uma nova IA passar a contribuir, ela entra nesta lista e passa a ser creditada nos commits com um trailer `Co-authored-by:`, como descrito no [AGENTS.md](AGENTS.md).
