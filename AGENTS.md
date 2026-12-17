# AGENTS.md

Instruções para agentes de IA e colaboradores que forem mexer neste projeto.

## Antes de começar

1. Leia [README.md](README.md), [ARCHITECTURE.md](ARCHITECTURE.md) e [TODO.md](TODO.md).
2. Rode `git status` e não sobrescreva mudanças locais que você não fez.
3. Entenda o sistema afetado antes de editar. Este projeto nasceu de vibecoding/spec-driven development, então parte do objetivo é tornar o código compreensível, não só fazer funcionar.
4. Prefira mudanças pequenas, revisáveis e com um objetivo claro por commit.

## Visão rápida

- Engine: **Godot 4.8**, GL Compatibility, GDScript
- Cena inicial: `scenes/main_menu.tscn`
- Cena principal do jogo: `scenes/main.tscn`
- Autoloads: `Inventory` (`scripts/inventory_manager.gd`) e `AudioManager` (`scripts/audio_manager.gd`)
- Viewport base: 480×270, com stretch `canvas_items`
- Build Windows: `build.ps1` e preset em `export_presets.cfg`

## Regras importantes do Godot neste repo

- **Não mova ou renomeie arquivos casualmente.** Cenas, scripts e recursos se referenciam por caminhos `res://` e UIDs. Se precisar reorganizar pastas, faça pelo editor do Godot ou atualize todas as referências e teste a abertura do projeto.
- Mantenha os arquivos `.import` e `.gd.uid` versionados junto dos assets e scripts correspondentes.
- Não versione `.godot/`, `builds/` nem `export/`; eles já estão no `.gitignore`.
- Ao adicionar um script novo, deixe o Godot gerar o `.uid` correspondente (`godot --headless --editor --path . --quit`).
- Ao referenciar uma nova classe (`class_name`) em scripts carregados cedo (como autoloads ou cenas principais), use `const Alias := preload("res://scripts/...")` para não depender do cache local `.godot/global_script_class_cache.cfg` em clones novos.
- Ao adicionar asset externo, registre a origem e a licença. Não presuma que um sprite, fonte ou som pode ser redistribuído.
- Áudio em WAV pesa bastante neste projeto. Para músicas novas, prefira OGG Vorbis, salvo motivo específico.

## Estilo de código

- Use tabs para indentação, como o restante do GDScript do projeto.
- Prefira tipagem estática quando ela deixar a intenção clara, sem transformar uma correção pequena em refatoração gigante.
- Use `class_name` apenas quando a classe for reutilizada ou instanciada por outros scripts, seguindo o padrão atual dos critters e componentes de UI.
- Prefira sinais para comunicação entre sistemas em vez de acoplamento direto novo. Os autoloads já expõem sinais de inventário e áudio.
- Evite `print()` de depuração no código final. Se precisar registrar algo, use `push_warning()` ou `push_error()` com contexto útil.
- Não esconda erro com retorno silencioso quando o jogador ou o desenvolvedor precisa saber que algo falhou.
- Comentários devem explicar o porquê de regras e decisões, não repetir o que o código já diz.

## Regras de UI e Itens

- **UI enxuta (sem marcadores ou textos informativos excessivos):** evite adicionar contadores entre parênteses em abas/filtros, legendas de ajuda, subtítulos óbvios ou avisos fixos de estado na interface. Só adicione marcadores, contadores ou textos informativos extras quando o usuário solicitar explicitamente.
- **Dimensionamento adaptativo ao conteúdo:** painéis, modais e janelas com abas (como o inventário) devem ajustar largura e altura dinamicamente ao conteúdo necessário da aba ou estado ativo, evitando grandes espaços vazios não utilizados e sempre respeitando os limites da viewport base (`480×270`).
- **Todo item novo deve ter sprite em todos os contextos:** ao criar qualquer item novo no `Inventory`, garanta que ele tenha sprite/visual funcional **na mão do personagem** (quando selecionado na hotbar), **no chão** (como `Pickup` ao dropar ou cair de recursos) e **em baús/inventário** (ícone nítido nos slots).

## Pontos quentes conhecidos

- `scripts/player.gd` é o maior script do projeto e concentra movimento, pulo, stamina, ferramentas, animações, estados especiais e câmera. Não adicione responsabilidades novas nele sem considerar extrair um componente.
- `scripts/audio_manager.gd`, `scripts/inventory_ui.gd`, `scripts/deep_forest_border.gd` e `scripts/settings_panels.gd` também são grandes. Leia o arquivo inteiro antes de alterar comportamento.
- Boa parte da UI é construída por código, principalmente em `settings_panels.gd`, `inventory_ui.gd`, `main_menu.gd` e `dev_music_panel.gd`. Confira os painéis no jogo depois de mexer neles.
- A suíte automatizada cobre inventário, componentes do jogador, regressões e fluxo ponta a ponta em modo headless. Validação manual no editor continua recomendada para sensação visual e sonora em gameplay real.

## Como validar uma mudança

1. Abra o projeto no Godot 4.8 e confirme que não há erro de importação ou de script.
2. Rode o jogo a partir do menu principal.
3. Teste o fluxo alterado e os fluxos vizinhos. Exemplos:
   - Ferramenta: equipar, usar na árvore/pedra, coletar drop e conferir o inventário.
   - Áudio: trocar faixa, pausar, mudar volume, fechar e reabrir o jogo para conferir a persistência.
   - UI: abrir e fechar inventário, pausa, música/sons e controles com teclado e mouse.
   - Animação: testar em todas as direções e estados afetados, não só parado.
4. Se tiver o executável do Godot no PATH, rode a checagem rápida e a suíte de testes headless:

```bash
godot --headless --path . --quit
godot --headless --audio-driver Dummy --path . --script res://tests/run_tests.gd
```

Isso pega erros de carregamento, regressões de inventário/jogador e falhas de fluxo, mas não substitui jogar.

## Documentação

- Mudou controle, feature visível ou forma de rodar/buildar? Atualize o `README.md`.
- Mudou responsabilidade de um sistema, fluxo entre cenas ou autoload? Atualize o `ARCHITECTURE.md`.
- Criou uma regra nova para quem desenvolve? Registre aqui no `AGENTS.md`.
- Não documente como pronto algo que ainda é ideia. Separe claramente o que existe do que é roadmap.

## Git

- Commits pequenos e descritivos, um assunto por commit.
- Não misture reorganização de pastas com mudança de gameplay no mesmo commit.
- Não faça commit de build exportada, cache do Godot ou arquivo temporário.
- Antes de propor merge ou push, mostre o resumo do diff e o que foi testado.

### Crédito às IAs contribuidoras

Toda IA que ajuda a fazer um commit deve ser creditada como coautora, com um trailer `Co-authored-by:` no fim da mensagem do commit (uma linha por IA, sem linha em branco entre elas). Use o e-mail associado à conta da IA no GitHub para ela aparecer como contribuidora do repositório:

```text
Co-authored-by: meta-muse-ai <364578423+meta-muse-ai@users.noreply.github.com>
Co-authored-by: gemini-code-assist[bot] <176961590+gemini-code-assist[bot]@users.noreply.github.com>
```

- **Nico / Muse** (Meta): `meta-muse-ai <364578423+meta-muse-ai@users.noreply.github.com>`
- **Gemini** (Google): `gemini-code-assist[bot] <176961590+gemini-code-assist[bot]@users.noreply.github.com>`
- **Antigravity** (Google DeepMind): `antigravity-ai <antigravity-ai@users.noreply.github.com>`
- **Codex** (OpenAI): `Codex <noreply@openai.com>`

Se uma IA nova contribuir e ainda não estiver nesta lista nem nos créditos do `README.md`, adicione ela nos dois lugares no mesmo commit em que ela estrear. Credite apenas as IAs que realmente ajudaram naquele commit.
