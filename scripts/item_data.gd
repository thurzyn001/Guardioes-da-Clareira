class_name ItemData
extends Resource
## Metadata for an inventory item or tool.

@export var id: String = ""
@export var display_name: String = ""
@export var description: String = ""
@export var icon: Texture2D
@export var is_tool: bool = false
@export var tool_kind: String = ""
@export var base_damage: int = 1
@export var bonus_target: String = ""
@export var bonus_damage: int = 2
@export var max_stack: int = 99
@export var equip_slot: String = ""
@export var placeable_kind: String = ""
