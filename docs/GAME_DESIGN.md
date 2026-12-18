# Game Design & Roadmap — Guardiões da Clareira

> [!IMPORTANT]
> Este documento define a visão oficial de design, narrativa e sistemas planejados para as próximas fases do projeto. As mecânicas aqui descritas servem como especificação e **não** estão todas implementadas no protótipo atual (veja [README.md](../README.md) e [ARCHITECTURE.md](../ARCHITECTURE.md) para o estado atual).

---

## 1. Premissa Oficial

Em uma clareira serena cercada por pinheiros antigos e um muro de pedra coberto de musgo, você desperta sem nome nem lembranças, cercado apenas pelo canto dos pássaros, pequenos animais curiosos e ferramentas simples de pedra. Durante a calmaria do refúgio iluminado por lanternas âmbar, o jogador coleta recursos, observa a natureza viva e decifra cartas poéticas deixadas pelos últimos vigias (caídas no chão, presas no muro ou em árvores e pedras); mas além do portão norte estende-se um bosque sem sol onde olhos amarelos vigiam na escuridão — e restaurar a luz será a única forma de descobrir o que aconteceu ao lugar e a quem você é.

---

## 2. Propostas de Nome Oficial (Jogo e Protagonista)

Para decisão final do autor no `TODO.md`:

| Opção | Nome do Jogo | Nome do Protagonista | Enfoque |
| :--- | :--- | :--- | :--- |
| **1 (Recomendada)** | **Lumiar** *(ou **Clareira de Âmbar**)* | **Lino** | Evoca a fronteira entre a luz acolhedora das lanternas e o breu do norte |
| **2** | **Além do Musgo** | **Noa** | Destaca o mistério do muro antigo e a exploração gradual |
| **Escolhido (Jogo)** | **Guardiões da Clareira** | **Téo** *(em aberto)* | Foca no papel das sentinelas, resina de pinheiro e proteção do refúgio |

---

## 3. Universo Além do Muro de Pedra (*O Bosque Sem Sol*)

- **O que existe além do muro:** Uma trilha antiga cortada por **Santuários Apagados** (ruínas de postos de vigia onde lanternas rúnicas de resina mantinham a névoa e as criaturas das sombras afastadas).
- **História:** Os antigos habitantes extraíam **resina dourada dos pinheiros** para abastecer os postes do muro. Quando a última caravana tentou reacender o santuário mais fundo ao norte sem proteção suficiente, a luz falhou e os caminhos se fecharam.
- **As entidades de olhos amarelos:** Não são monstros de combate tradicional; são **Espreitadores da Penumbra** atraídos pelo movimento brusco e pela ausência de fogo. Luzes fortes os mantêm a distância e revelam o caminho seguro.

---

## 4. Decisões de Gameplay: Luz, Ciclo Dia/Noite e Tensão

1. **Papel das Lanternas e da Luz:**
   - **Lanternas do Muro (fixas):** Definem a zona segura da clareira, espantando olhos amarelos e regenerando coragem/estamina ao redor.
   - **Lanterna Portátil de Resina (planejada):** Equipada na hotbar ou espaço dedicado. Consome carga gradualmente enquanto ativa além do muro; ao se apagar, a escuridão fecha o campo de visão e os olhos se aproximam.
2. **Ciclo Dia/Noite (Decisão):**
   - **Sim, ciclo suave e não-punitivo dentro da clareira:** Amanhecer, tarde dourada e crepúsculo/noite aconchegante (alinhado com as faixas *"Golden Afternoon"*, *"Pastel Sunset"* e *"Starry Campfire"* já presentes!). Na clareira, a noite traz vagalumes e lanternas mais brilhantes sem perigo letal; além do muro, a escuridão é constante.
3. **Inimigos vs. Tensão Ambiental (Decisão):**
   - **Foco em tensão ambiental e furtividade/luz**, com encontros pontuais em que a espada de pedra/tocha serve para afugentar ou cortar obstáculos sombrios, preservando o tom aconchegante (*cozy-mystery*) sem transformar o jogo em combate punitivo constante.

---

## 5. Especificação do Sistema de Save (`user://savegame.json`)

Formato planejado com versionamento de schema para evolução segura:

```json
{
  "schema_version": 1,
  "saved_at": "2026-12-13T20:00:00",
  "player": {
    "position": [8.0, 8.0],
    "stamina": 100.0,
    "body_sector": 2
  },
  "inventory": {
    "selected_hotbar_index": 0,
    "slots": [
      {"item_id": "stone_sword", "count": 1},
      {"item_id": "stone_pickaxe", "count": 1},
      {"item_id": "stone_axe", "count": 1}
    ]
  },
  "lore": {
    "read_signs": ["north_gate", "west_watch"]
  },
  "world": {
    "harvestables": [
      {"kind": "tree", "pos": [120.0, -40.0], "hp": 4}
    ]
  }
}
```

- **Gatilhos sugeridos:** Botão *"Continuar"* / *"Novo Jogo"* no Menu Principal, salvamento automático ao sair pelo menu de pausa e opção manual de salvar junto à fogueira/acampamento.

---

## 6. Roadmap de Ferramentas, Recursos e Construções

| Categoria | Item / Estrutura | Receita sugerida | Função na gameplay |
| :--- | :--- | :--- | :--- |
| **Recurso** | **Resina de Pinheiro** | Drop secundário raro de árvores | Combustível para tochas e lanternas |
| **Recurso** | **Fibra / Folha Seca** | Tufos de grama cortados | Confecção de tochas, cordas e tenda |
| **Ferramenta** | **Tocha de Madeira** | `2 Madeira + 1 Resina` | Luz portátil temporária (permite cruzar o portão norte) |
| **Ferramenta** | **Lanterna de Vigia** | `4 Pedra + 2 Madeira + 3 Resina` | Luz portátil durável e recarregável |
| **Construção** | **Fogueira Aconchegante** | `5 Madeira + 4 Pedra` | Ponto de descanso rápido, recuperação acelerada e save manual |
| **Construção** | **Poste de Lanterna** | `3 Madeira + 2 Pedra + 2 Resina` | Expande a zona iluminada ao longo da trilha norte |
| **Construção** | **Bancada de Pedra** | `6 Madeira + 6 Pedra` | Desbloqueia crafting de ferramentas e lanternas |

---

## 7. Página do Projeto e Licenciamento (Preparação para Lançamento)

### Opções de Licença (para escolha final do autor)
- **Código (`scripts/`, `scenes/`, `tests/`):** **MIT License** (simples, permissiva, padrão em protótipos open-source Godot).
- **Assets originais (`assets/`):** **CC BY-NC 4.0** (permite compartilhamento com crédito sem uso comercial de terceiros) ou **All Rights Reserved** enquanto a identidade comercial do jogo é definida.

### Template de Página (itch.io / GitHub Releases)
- **Padrões de UI e Itens (Specs Obrigatórias):**
  - **Interface limpa:** evitar excesso de marcadores, contadores entre parênteses ou textos informativos fixos; só incluir quando explicitamente solicitado.
  - **Dimensionamento adaptativo:** janelas e painéis com abas (como o inventário) devem adaptar o espaço ocupado na tela (largura e altura) ao que a aba ativa realmente precisa, evitando grandes áreas vazias não utilizadas dentro da viewport base (`480×270`).
  - **Paridade visual de itens:** todo item novo deve obrigatoriamente ter sprite/visual exibido **na mão**, **em baús/inventário** e **no chão**.
- **Tagline:** *"Corte madeira, ouça os bichinhos da clareira e descubra por que ninguém cruza o muro sem levar uma luz."*
- **Destaques:**
  - Mundo 2D em pixel art com física suave, movimentação em 8 direções, corrida, agachamento, pulo em pedras e descanso.
  - Fauna reativa (pássaros, esquilos, guaxinins, borboletas, joaninhas e minhocas) que reage à sua velocidade e postura.
  - Trilha sonora original com 10 faixas e mixer independente para música, fauna, vento, grama e folhas.
  - Mistério ambiental com placas de lore e fronteira iluminada ao norte.
- **Checklist de mídia para captura:**
  1. Print da clareira ensolarada com jogador colhendo madeira e barra de estamina visível.
  2. Print do portão norte à meia-luz com lanternas e olhos amarelos entre os pinheiros.
  3. Print do menu de inventário + HUD de objetivos *"Primeiros Passos"*.
  4. GIF/vídeo curto (20–30s) mostrando ciclo de coleta, animais fugindo ao correr e leitura da placa do portão.
