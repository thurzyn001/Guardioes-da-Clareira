class_name LoreLocatorHud
extends CanvasLayer
## Screen-space proximity compass arrows pointing toward nearby unread lore letters.

@export var detect_radius: float = 165.0
@export var close_hide_radius: float = 20.0
@export var orbit_radius: float = 25.0

var active_arrows: Array[Dictionary] = []

var _canvas: _ArrowCanvas
var _elapsed: float = 0.0


func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_PAUSABLE
	add_to_group("lore_locator_hud")
	_canvas = _ArrowCanvas.new()
	_canvas.owner_hud = self
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_canvas)


func _process(delta: float) -> void:
	_elapsed += delta
	refresh_arrows()


func refresh_arrows() -> void:
	active_arrows.clear()
	var tree := get_tree()
	if tree == null:
		_sync_canvas()
		return

	var reader := tree.get_first_node_in_group("lore_reader_modal")
	var reader_open := reader != null and reader.has_method("is_open") and bool(reader.call("is_open"))
	var player := tree.get_first_node_in_group("player") as Node2D
	var player_reading: bool = player != null and (player.get("is_reading_sign") == true or player.get("is_in_cutscene") == true or player.get("is_using_chest") == true)

	var mp_blocked := MultiplayerManager != null and MultiplayerManager.is_local_menu_blocking()
	if Inventory.is_inventory_open or tree.paused or mp_blocked or player_reading or reader_open or player == null or not is_instance_valid(player):
		_sync_canvas()
		return

	var vp := get_viewport()
	if vp == null:
		_sync_canvas()
		return

	var canvas_xform := vp.get_canvas_transform()
	var player_center_world := player.global_position + Vector2(0.0, -8.0)
	var player_screen := canvas_xform * player_center_world

	var candidates: Array[Node] = []
	var seen_ids: Dictionary = {}
	for group_name in ["lore_signs", "lore_locator_targets"]:
		for node in tree.get_nodes_in_group(group_name):
			if node is Node2D and is_instance_valid(node):
				var iid := node.get_instance_id()
				if not seen_ids.has(iid):
					seen_ids[iid] = true
					candidates.append(node)

	for node in candidates:
		var target := node as Node2D
		if target.get("has_been_read") == true:
			continue
		if target.has_method("should_show_locator_arrow") and not bool(target.call("should_show_locator_arrow")):
			continue
		var sign_id := String(target.get("sign_id")) if "sign_id" in target and target.get("sign_id") != null else ""
		if not sign_id.is_empty() and Inventory.has_important_letter(sign_id):
			continue

		var dist := player.global_position.distance_to(target.global_position)
		if dist > detect_radius or dist < close_hide_radius:
			continue

		var outer_alpha := clampf((detect_radius - dist) / 28.0, 0.0, 1.0)
		var inner_alpha := clampf((dist - close_hide_radius) / 8.0, 0.0, 1.0)
		var alpha := minf(outer_alpha, inner_alpha)
		if alpha <= 0.02:
			continue

		var target_screen := canvas_xform * target.global_position
		var dir_screen := (target_screen - player_screen).normalized()
		if dir_screen == Vector2.ZERO:
			dir_screen = Vector2.UP

		active_arrows.append({
			"target": target,
			"target_id": sign_id,
			"distance": dist,
			"alpha": alpha,
			"player_screen": player_screen,
			"target_screen": target_screen,
			"dir_screen": dir_screen,
		})

	_sync_canvas()


func _sync_canvas() -> void:
	if _canvas:
		_canvas.visible = not active_arrows.is_empty()
		_canvas.queue_redraw()


class _ArrowCanvas extends Control:
	var owner_hud: LoreLocatorHud

	func _draw() -> void:
		if owner_hud == null or owner_hud.active_arrows.is_empty():
			return
		var vp_rect := get_viewport_rect().size
		var t := owner_hud._elapsed
		for idx in range(owner_hud.active_arrows.size()):
			var info: Dictionary = owner_hud.active_arrows[idx]
			var player_screen: Vector2 = info["player_screen"]
			var dir: Vector2 = info["dir_screen"]
			var alpha: float = info["alpha"]
			var bob := sin(t * 4.4 + float(idx) * 1.2) * 2.2
			var center := player_screen + dir * (owner_hud.orbit_radius + bob)
			center.x = clampf(center.x, 14.0, maxf(14.0, vp_rect.x - 14.0))
			center.y = clampf(center.y, 14.0, maxf(14.0, vp_rect.y - 14.0))

			var perp := Vector2(-dir.y, dir.x)
			# Dark warm outline chevron behind bright parchment-gold arrow for high contrast on any terrain
			var tip_out := center + dir * 5.5
			var left_out := center - dir * 3.0 + perp * 4.8
			var notch_out := center - dir * 1.2
			var right_out := center - dir * 3.0 - perp * 4.8
			draw_colored_polygon(
				PackedVector2Array([tip_out, left_out, notch_out, right_out]),
				Color(0.20, 0.12, 0.14, alpha * 0.94)
			)

			var tip_in := center + dir * 4.0
			var left_in := center - dir * 2.0 + perp * 3.3
			var notch_in := center - dir * 0.6
			var right_in := center - dir * 2.0 - perp * 3.3
			draw_colored_polygon(
				PackedVector2Array([tip_in, left_in, notch_in, right_in]),
				Color(1.0, 0.89, 0.48, alpha)
			)

			# Small warm inner highlight dot to hint "letter glint"
			var glint_alpha := alpha * (0.7 + 0.3 * sin(t * 6.0 + float(idx)))
			draw_circle(center - dir * 4.8, 1.5, Color(1.0, 0.96, 0.78, glint_alpha))
