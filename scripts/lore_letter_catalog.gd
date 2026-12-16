class_name LoreLetterCatalog
extends RefCounted
## Catalog of rhyming lore poems ("cartas deixadas") and discovery surface hints.

const ANCHOR_HINTS := {
	"ground": "Encontrada caída no chão",
	"wall": "Encontrada colada no muro",
	"tree": "Encontrada presa em uma árvore",
	"rock": "Encontrada sobre uma pedra",
}

const LETTERS := [
	{
		"id": "north_gate",
		"title": "Carta do Portão",
		"allowed_kinds": [],
		"anchor_zone": "north_gate",
		"anchor_center": Vector2(0.0, -440.0),
		"anchor_max_distance": 175.0,
		"poem": "\"Além deste muro de pedra e de musgo,\nos altos pinheiros escondem o breu.\nMil olhos amarelos vigiam no escuro\no menor descuido de quem se perdeu.\n\nAs luzes no muro seguram o que espreita,\nmantendo a clareira em paz e segurança.\nJamais entre aí sem levar uma luz —\nquem vai no escuro não volta à bonança.\"",
	},
	{
		"id": "west_watch",
		"title": "Carta do Último Vigia",
		"allowed_kinds": [],
		"anchor_center": Vector2(8.0, 8.0),
		"anchor_max_distance": 210.0,
		"min_wall_distance": 240.0,
		"spawns_starter_backpack": true,
		"poem": "\"A seiva dourada que escorre do pinho\nalimenta os postes de brilho âmbar-claro.\nEnquanto o zumbido aquecer a fronteira,\nnenhuma penumbra atravessa o reparo.\n\nParti pela trilha com tocha já fraca,\nbuscando os altares que o tempo apagou.\nDeixei meu machado, picareta e espada\nàs mãos de quem hoje na relva acordou.\"",
	},
	{
		"id": "east_pact",
		"title": "Carta da Clareira Viva",
		"allowed_kinds": [],
		"min_wall_distance": 240.0,
		"poem": "\"Se corres com pressa, o esquilo se esconde\ne o tímido bando se lança a voar;\nmas quem anda leve ou se agacha na grama\nvê toda a clareira sair pra brincar.\n\nRecolhe a madeira e as pedras do campo\nenquanto há descanso, calor e guarida.\nPois cada lanterna que erguemos acesa\nalarga o refúgio que guarda esta vida.\"",
	},
	{
		"id": "south_camp",
		"title": "Carta dos Santuários",
		"allowed_kinds": [],
		"min_wall_distance": 240.0,
		"poem": "\"Se abriste os teus olhos sem nome ou memória,\nnão temas o vento que sopra do norte:\no musgo da pedra conhece os viajantes\nque chegam cansados tentando outra sorte.\n\nAlém do portão dormem velhos santuários,\nesperando a chama que um dia tombou.\nPrepara teu fôlego, junta tua lenha —\nsó cruza a floresta quem luz carregou.\"",
	},
]


static func get_place_hint(kind: String, custom_hint: String = "") -> String:
	if not custom_hint.is_empty():
		return custom_hint
	return String(ANCHOR_HINTS.get(kind, "Encontrada pela clareira"))
