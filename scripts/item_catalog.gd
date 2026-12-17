class_name ItemCatalog
extends RefCounted
## Central registry of all item definitions (tools, resources, placeables, equipment, and key items).

const ItemDataScript := preload("res://scripts/item_data.gd")

const ITEM_DEFS: Array[Dictionary] = [
	{
		"id": "stone_sword",
		"display_name": "Espada de Pedra",
		"description": "Corta grama do chão e causa dano em criaturas.",
		"icon_path": "res://assets/sprites/items/stone_sword.png",
		"is_tool": true,
		"tool_kind": "sword",
		"base_damage": 1,
		"bonus_target": "enemy",
		"bonus_damage": 2,
		"max_stack": 1,
	},
	{
		"id": "stone_pickaxe",
		"display_name": "Picareta de Pedra",
		"description": "Quebra apenas pedras e minérios.",
		"icon_path": "res://assets/sprites/items/stone_pickaxe.png",
		"is_tool": true,
		"tool_kind": "pickaxe",
		"base_damage": 0,
		"bonus_target": "rock",
		"bonus_damage": 2,
		"max_stack": 1,
	},
	{
		"id": "stone_axe",
		"display_name": "Machado de Pedra",
		"description": "Corta apenas árvores.",
		"icon_path": "res://assets/sprites/items/stone_axe.png",
		"is_tool": true,
		"tool_kind": "axe",
		"base_damage": 0,
		"bonus_target": "tree",
		"bonus_damage": 2,
		"max_stack": 1,
	},
	{
		"id": "wood",
		"display_name": "Madeira",
		"description": "Recurso obtido ao cortar árvores.",
		"icon_path": "res://assets/sprites/items/wood.png",
		"max_stack": 99,
	},
	{
		"id": "stone",
		"display_name": "Pedra",
		"description": "Recurso obtido ao quebrar rochas.",
		"icon_path": "res://assets/sprites/items/stone.png",
		"max_stack": 99,
	},
	{
		"id": "grass",
		"display_name": "Grama",
		"description": "Fibras de grama colhidas no chão com a espada.",
		"icon_path": "res://assets/sprites/items/grass.png",
		"max_stack": 99,
	},
	{
		"id": "sap",
		"display_name": "Seiva",
		"description": "Seiva dourada colhida de árvores da clareira.",
		"icon_path": "res://assets/sprites/items/sap.png",
		"max_stack": 99,
	},
	{
		"id": "stick",
		"display_name": "Graveto",
		"description": "Obtido de árvores ou refinado a partir de madeira.",
		"icon_path": "res://assets/sprites/items/stick.png",
		"max_stack": 99,
	},
	{
		"id": "shell",
		"display_name": "Concha",
		"description": "Uma concha lisa trazida pelas ondas da praia.",
		"icon_path": "res://assets/sprites/items/shell.png",
		"max_stack": 99,
	},
	{
		"id": "chest",
		"display_name": "Baú",
		"description": "Baú de madeira construído com 8 madeiras.",
		"icon_path": "res://assets/sprites/items/chest.png",
		"max_stack": 16,
		"placeable_kind": "chest",
	},
	{
		"id": "simple_torch",
		"display_name": "Tocha Simples",
		"description": "Fonte de luz feita com grama, seiva e gravetos (WIP).",
		"icon_path": "res://assets/sprites/items/simple_torch.png",
		"max_stack": 1,
	},
	{
		"id": "watcher_backpack",
		"display_name": "Mochila do Vigia",
		"description": "Expande o inventário para 3 fileiras.",
		"icon_path": "res://assets/sprites/starter_backpack.png",
		"max_stack": 1,
		"equip_slot": "backpack",
	},
	{
		"id": "lore_letter",
		"display_name": "Carta Deixada",
		"description": "Registro poético deixado pelos vigias da clareira.",
		"icon_path": "res://assets/sprites/lore_letter.png",
		"max_stack": 1,
	},
]


static func build_registry() -> Dictionary:
	var registry: Dictionary = {}
	for def in ITEM_DEFS:
		var item: ItemData = ItemDataScript.new()
		item.id = String(def["id"])
		item.display_name = String(def.get("display_name", item.id))
		item.description = String(def.get("description", ""))
		var icon_path := String(def.get("icon_path", ""))
		if not icon_path.is_empty():
			item.icon = load(icon_path)
		item.is_tool = bool(def.get("is_tool", false))
		item.tool_kind = String(def.get("tool_kind", ""))
		item.base_damage = int(def.get("base_damage", 0))
		item.bonus_target = String(def.get("bonus_target", ""))
		item.bonus_damage = int(def.get("bonus_damage", 0))
		item.max_stack = int(def.get("max_stack", 1))
		item.equip_slot = String(def.get("equip_slot", ""))
		item.placeable_kind = String(def.get("placeable_kind", ""))
		registry[item.id] = item
	return registry
