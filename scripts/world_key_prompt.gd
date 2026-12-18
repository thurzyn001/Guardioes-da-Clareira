class_name WorldKeyPrompt
extends Sprite2D
## Crisp pixel-art interaction button prompt ([R] keycap + left-click mouse icon, zero text)
## that gently bobs above interactable objects when the player is nearby.

const PROMPT_TEX := preload("res://assets/sprites/ui/prompt_interact.png")

var base_position: Vector2 = Vector2(0.0, -20.0)
var _pulse_time: float = 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	texture = PROMPT_TEX
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = 26
	visible = false
	position = base_position


func set_anchor_pos(pos: Vector2) -> void:
	base_position = pos
	position = pos


func _process(delta: float) -> void:
	if not visible:
		return
	_pulse_time += delta
	position = base_position + Vector2(0.0, sin(_pulse_time * 4.5) * 1.15)
