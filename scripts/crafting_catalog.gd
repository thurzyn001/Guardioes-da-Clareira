class_name CraftingCatalog
extends RefCounted
## Central crafting recipe definitions and craft validation (including WIP locks).

const RECIPES: Array[Dictionary] = [
	{
		"id": "chest",
		"name": "Baú",
		"output_id": "chest",
		"output_amount": 1,
		"wip": false,
		"description": "Baú de madeira para guardar seus recursos.",
		"ingredients": [
			{"item_id": "wood", "amount": 8},
		],
	},
	{
		"id": "stick_from_wood",
		"name": "Gravetos (Refinar)",
		"output_id": "stick",
		"output_amount": 2,
		"wip": false,
		"description": "Refina gravetos a partir de madeira (também caem de árvores).",
		"ingredients": [
			{"item_id": "wood", "amount": 1},
		],
	},
	{
		"id": "simple_torch",
		"name": "Tocha Simples",
		"output_id": "simple_torch",
		"output_amount": 1,
		"wip": true,
		"wip_message": "Erro WIP: A Tocha Simples ainda está em desenvolvimento e não pode ser construída.",
		"description": "Feita com grama (cortada com espada), seiva de árvore e gravetos.",
		"ingredients": [
			{"item_id": "grass", "amount": 2},
			{"item_id": "sap", "amount": 1},
			{"item_id": "stick", "amount": 2},
		],
	},
]


static func get_recipe(recipe_id: String) -> Dictionary:
	for r in RECIPES:
		if String(r.get("id", "")) == recipe_id:
			return r
	return {}


static func has_all_ingredients(recipe: Dictionary, inv: Node = null) -> bool:
	var target_inv: Node = inv if inv != null else Inventory
	var ingredients: Array = recipe.get("ingredients", [])
	for ing in ingredients:
		var item_id := String(ing.get("item_id", ""))
		var needed := int(ing.get("amount", 1))
		if int(target_inv.call("get_item_count", item_id)) < needed:
			return false
	return true


static func try_craft(recipe_id: String, inv: Node = null) -> Dictionary:
	var target_inv: Node = inv if inv != null else Inventory
	var recipe := get_recipe(recipe_id)
	if recipe.is_empty():
		return {"ok": false, "wip": false, "message": "Receita desconhecida."}

	if bool(recipe.get("wip", false)):
		return {
			"ok": false,
			"wip": true,
			"message": String(recipe.get("wip_message", "Erro WIP: Este item ainda não pode ser construído.")),
		}

	if not has_all_ingredients(recipe, target_inv):
		return {
			"ok": false,
			"wip": false,
			"message": "Faltam materiais para construir %s." % String(recipe.get("name", recipe_id)),
		}

	var output_id := String(recipe.get("output_id", ""))
	var output_amount := int(recipe.get("output_amount", 1))
	if not bool(target_inv.call("has_space_for", output_id, output_amount)):
		# Check if consuming ingredients frees an entire slot
		var frees_slot := false
		for ing in recipe.get("ingredients", []):
			var ing_id := String(ing.get("item_id", ""))
			var ing_need := int(ing.get("amount", 1))
			if int(target_inv.call("get_item_count", ing_id)) == ing_need:
				frees_slot = true
				break
		if not frees_slot:
			return {
				"ok": false,
				"wip": false,
				"message": "Sem espaço no inventário para %s." % String(recipe.get("name", recipe_id)),
			}

	for ing in recipe.get("ingredients", []):
		target_inv.call("remove_item", String(ing.get("item_id", "")), int(ing.get("amount", 1)))

	target_inv.call("add_item", output_id, output_amount)
	return {
		"ok": true,
		"wip": false,
		"message": "Construído: %s (%dx)!" % [String(recipe.get("name", output_id)), output_amount],
	}
