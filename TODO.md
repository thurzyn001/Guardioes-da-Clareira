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
- [ ] Revisar os documentos acima e dar push no commit de documentação
- [ ] Listar os bugs conhecidos, um por item, com passos para reproduzir
- [ ] Testar o fluxo completo: menu → jogo → coletar recurso → inventário → pausa → voltar ao menu
- [ ] Confirmar se há arquivos locais importantes ainda não commitados no GitHub

## Bugs e correções

- [ ] Catalogar bugs de animação do personagem por direção e estado
  - [ ] Andar e correr
  - [ ] Agachar
  - [ ] Pular e cair
  - [ ] Usar espada, picareta e machado
  - [ ] Sentar, dormir e acordar
  - [ ] Fidgets e estados especiais
- [ ] Revisar colisão do jogador com árvores, pedras e limites do mundo
- [x] Corrigir buraco no caminho da floresta que permite entrar atrás do muro de pedra (colisão faltando ou falha na WorldBounds) — commit 2a77f61 (TODO) + correção real: gap do muro fechado + WorldBounds estendido
- [ ] Revisar respawn de árvores e pedras para não nascer em lugar inválido
- [ ] Conferir se drops sempre podem ser coletados e empilhados
- [ ] Testar inventário cheio, troca de slots e arrastar itens
- [ ] Testar pausa, menu de música e configurações com teclado e mouse
- [ ] Verificar se o painel rápido de música deve continuar acessível na build final

## Organização do código

- [ ] Quebrar `scripts/player.gd` em componentes menores, um passo por vez
  - [ ] Separar movimento e pulo
  - [ ] Separar stamina
  - [ ] Separar uso de ferramenta
  - [ ] Separar animações e estados especiais
  - [ ] Separar câmera e efeitos
- [ ] Avaliar separar catálogo de faixas, reprodução e persistência em `scripts/audio_manager.gd`
- [ ] Avaliar separar HUD, inventário e pausa em `scripts/inventory_ui.gd`
- [ ] Padronizar comentários e nomes onde estiver confuso, sem refatorar tudo de uma vez
- [ ] Criar testes automatizados para regras simples, como inventário e empilhamento
- [ ] Fazer commits menores e mais frequentes daqui em diante

## Arte e sprites

- [ ] Definir nome oficial do jogo
- [ ] Definir nome oficial do personagem principal
- [ ] Revisar sprites do personagem em todas as direções e animações
- [ ] Revisar sprites de árvores, pedras, grama e itens
- [ ] Conferir consistência de paleta, contorno e escala em pixel art
- [ ] Registrar origem e licença de cada asset externo usado
- [ ] Criar arte de capa/ícone final quando o nome do jogo for definido

## Áudio

- [ ] Converter músicas de WAV para OGG para reduzir o tamanho do repositório
- [ ] Revisar volume e loop das 10 faixas de música
- [ ] Revisar sons ambientes e efeitos repetitivos
- [ ] Confirmar origem e licença de músicas e efeitos sonoros

## Gameplay e lore

- [ ] Escrever a premissa oficial do jogo em um parágrafo
- [ ] Definir o que existe além do muro de pedra
- [ ] Definir o papel das lanternas e da luz na gameplay
- [ ] Criar objetivo inicial claro para o jogador
- [ ] Expandir placas e fragmentos de lore pela clareira
- [ ] Decidir se haverá ciclo dia/noite
- [ ] Decidir se haverá inimigos, perigo ou apenas tensão ambiental
- [ ] Planejar sistema de save do progresso
- [ ] Planejar novas ferramentas, recursos e construções

## Polimento e lançamento

- [ ] Testar em resoluções e tamanhos de janela diferentes
- [ ] Testar build Windows gerada por `build.ps1`
- [ ] Adicionar tela de créditos
- [ ] Definir licença do código e dos assets
- [ ] Preparar página do projeto com descrição, imagens e vídeo curto
- [ ] Fazer uma build jogável para outras pessoas testarem e anotar o feedback

## Ideias soltas

- [ ] Anotar aqui qualquer ideia nova antes de implementar, para não interromper a tarefa atual
