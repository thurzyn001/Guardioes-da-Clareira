class_name PlacementGrid
extends Node2D
## Renders a green bordered tile grid around the player whenever holding a placeable item,
## showing only valid spots away from the gate, walls, resources, buildings, and interactive props.

const WorldLayoutScript := preload("res://scripts/world_layout.gd")

const CELL_SIZE: float = 16.0
const MIN_PLAYER_DIST: float = 16.0
const MAX_PLACE_DIST: float = 72.0

# Safe interior bounds keeping comfortable clearance from all 4 map borders, north wall, & south beach/pier
const SAFE_MIN_X: float = WorldLayoutScript.SAFE_PLACE_MIN_X
const SAFE_MAX_X: float = WorldLayoutScript.SAFE_PLACE_MAX_X
const SAFE_MIN_Y: float = WorldLayoutScript.SAFE_PLACE_MIN_Y
const SAFE_MAX_Y: float = WorldLayoutScript.SAFE_PLACE_MAX_Y

# Northern gate entrance & dirt path keep-out corridor
const GATE_FORBID_HALF_X: float = WorldLayoutScript.GATE_FORBID_HALF_X
const GATE_FORBID_MAX_Y: float = WorldLayoutScript.GATE_FORBID_MAX_Y

const GROUP_CLEARANCES := {
	"trees": 24.0,
	"rocks": 22.0,
	"grass_tufts": 18.0,
	"world_chests": 15.0,
	"lore_signs": 26.0,
	"starter_backpacks": 24.0,
	"beach_palms": 24.0,
}

var _player: Node2D
var _active_item: ItemData = null
var _valid_cells: Array[Vector2i] = []
var _hovered_cell: Vector2i = Vector2i(99999, 99999)
var _has_valid_hover: bool = false
var _pulse_time: float = 0.0


func setup(player_node: Node2D) -> void:
	_player = player_node
	z_index = -3
	top_level = true
	global_position = Vector2.ZERO
	visible = false


func is_grid_active() -> bool:
	return visible and _active_item != null


func get_valid_cells() -> Array[Vector2i]:
	return _valid_cells.duplicate()


func get_valid_cell_count() -> int:
	return _valid_cells.size()


func _process(delta: float) -> void:
	_pulse_time += delta
	refresh_now()


func refresh_now() -> void:
	if _player == null or not is_instance_valid(_player):
		_deactivate()
		return
	var tree := get_tree()
	if tree == null or tree.paused or Inventory.is_inventory_open or (MultiplayerManager != null and MultiplayerManager.is_local_menu_blocking()):
		_deactivate()
		return
	if _player.get("is_reading_sign") == true or _player.get("is_in_cutscene") == true or _player.get("is_using_chest") == true:
		_deactivate()
		return

	var item := Inventory.get_equipped_item()
	if item == null or item.placeable_kind.is_empty():
		_deactivate()
		return

	_active_item = item
	visible = true
	_valid_cells.clear()

	var p_pos := _player.global_position
	var origin_cell := world_to_cell(p_pos)
	var span := int(ceil(MAX_PLACE_DIST / CELL_SIZE))
	for gy in range(origin_cell.y - span, origin_cell.y + span + 1):
		for gx in range(origin_cell.x - span, origin_cell.x + span + 1):
			var cell := Vector2i(gx, gy)
			var center := cell_to_world_center(cell)
			if can_place_at(self, _player, center, item.placeable_kind):
				_valid_cells.append(cell)

	_hovered_cell = world_to_cell(get_global_mouse_position())
	_has_valid_hover = _valid_cells.has(_hovered_cell)
	queue_redraw()


func _deactivate() -> void:
	var was_visible := visible
	visible = false
	_active_item = null
	_has_valid_hover = false
	if not _valid_cells.is_empty():
		_valid_cells.clear()
	if was_visible:
		queue_redraw()


func _draw() -> void:
	if not visible or _active_item == null:
		return

	var pulse := 0.5 + 0.5 * sin(_pulse_time * 4.5)
	var fill_col := Color(0.24, 0.84, 0.38, 0.22 + pulse * 0.05)
	var border_col := Color(0.38, 0.96, 0.52, 0.78)
	var hover_fill := Color(0.34, 0.96, 0.48, 0.40 + pulse * 0.08)
	var hover_border := Color(0.78, 1.0, 0.82, 0.98)

	for cell in _valid_cells:
		var top_left := Vector2(float(cell.x) * CELL_SIZE, float(cell.y) * CELL_SIZE)
		var rect := Rect2(top_left + Vector2(1.0, 1.0), Vector2(CELL_SIZE - 2.0, CELL_SIZE - 2.0))
		var is_hover := _has_valid_hover and cell == _hovered_cell
		draw_rect(rect, hover_fill if is_hover else fill_col, true)
		draw_rect(rect, hover_border if is_hover else border_col, false, 1.0)
		if is_hover and _active_item.icon:
			var icon_rect := Rect2(top_left + Vector2(0.0, -5.0), Vector2(CELL_SIZE, CELL_SIZE))
			draw_texture_rect(_active_item.icon, icon_rect, false, Color(0.88, 1.0, 0.90, 0.68))


static func world_to_cell(world_pos: Vector2) -> Vector2i:
	return Vector2i(int(floor(world_pos.x / CELL_SIZE)), int(floor(world_pos.y / CELL_SIZE)))


static func cell_to_world_center(cell: Vector2i) -> Vector2:
	return Vector2((float(cell.x) + 0.5) * CELL_SIZE, (float(cell.y) + 0.5) * CELL_SIZE)


static func snap_to_cell_center(world_pos: Vector2) -> Vector2:
	return cell_to_world_center(world_to_cell(world_pos))


static func can_place_at(context_node: Node2D, player: Node2D, world_center: Vector2, _placeable_kind: String = "") -> bool:
	if context_node == null or player == null or not is_instance_valid(player):
		return false

	# Must be within player's placement reach and not overlapping the player's body
	var p_dist := world_center.distance_to(player.global_position)
	if p_dist < MIN_PLAYER_DIST or p_dist > MAX_PLACE_DIST:
		return false

	# Keep well clear of all map borders and the northern mossy wall / ward lanterns
	if world_center.x < SAFE_MIN_X or world_center.x > SAFE_MAX_X:
		return false
	if world_center.y < SAFE_MIN_Y or world_center.y > SAFE_MAX_Y:
		return false

	# Keep clear of the northern gate opening, pillars, gate lantern, and entrance path
	if WorldLayoutScript.is_in_north_gate_corridor(world_center):
		return false

	# Keep clear of trees, rocks, grass tufts, chests, lore signs, starter backpacks, and remote players
	var tree := context_node.get_tree()
	if tree:
		for rnode in tree.get_nodes_in_group("remote_players"):
			if rnode is Node2D and is_instance_valid(rnode) and rnode != player:
				if (rnode as Node2D).global_position.distance_to(world_center) < MIN_PLAYER_DIST:
					return false
		for group_name in GROUP_CLEARANCES.keys():
			var min_clear := float(GROUP_CLEARANCES[group_name])
			for node in tree.get_nodes_in_group(String(group_name)):
				if node is Node2D and is_instance_valid(node) and not node.is_queued_for_deletion():
					if (node as Node2D).global_position.distance_to(world_center) < min_clear:
						return false

	# Physics fallback against any static walls, lantern posts, resources, buildings, or rocks
	if context_node.is_inside_tree() and context_node.get_world_2d() != null:
		var space := context_node.get_world_2d().direct_space_state
		if space:
			var query := PhysicsShapeQueryParameters2D.new()
			var shape := CircleShape2D.new()
			shape.radius = 7.5
			query.shape = shape
			query.transform = Transform2D(0.0, world_center)
			query.collide_with_bodies = true
			query.collision_mask = 1 | 4 | 16 | 32
			if not space.intersect_shape(query, 1).is_empty():
				return false

	return true
