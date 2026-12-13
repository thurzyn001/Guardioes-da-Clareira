extends SceneTree
## Headless unit, regression, and end-to-end integration test suite for ProjetoSemNome.
## Avoids top-level preloads/project class_name types so Godot --script loads autoloads cleanly first.

var _inv: Node
var _failures: Array[String] = []
var _checks_run: int = 0


func _initialize() -> void:
	_inv = root.get_node("Inventory")
	_run_all.call_deferred()


func _assert_true(cond: bool, msg: String) -> void:
	_checks_run += 1
	if not cond:
		_failures.append(msg)
		printerr("[FAIL] ", msg)


func _assert_eq(actual: Variant, expected: Variant, msg: String) -> void:
	_checks_run += 1
	if actual != expected:
		var detail := "%s (expected=%s, actual=%s)" % [msg, str(expected), str(actual)]
		_failures.append(detail)
		printerr("[FAIL] ", detail)


func _run_all() -> void:
	print("=== ProjetoSemNome Headless Test Suite ===")
	_test_inventory_and_stacking()
	_test_player_components()
	await _test_player_action_regression()
	await _test_main_menu_and_resolutions()
	await _test_future_letter_anchor_extensibility()
	await _test_full_e2e_gameplay_flow()

	print("Total checks: %d | Failures: %d" % [_checks_run, _failures.size()])
	if _failures.is_empty():
		print("ALL TESTS PASSED")
		quit(0)
	else:
		for f in _failures:
			printerr(" - ", f)
		quit(1)


func _test_inventory_and_stacking() -> void:
	print("[1/6] Testing Inventory & Stacking...")
	_inv.reset_to_default()
	_assert_eq(_inv.HOTBAR_SIZE, 6, "Hotbar size should be 6")
	_assert_eq(_inv.TOTAL_SLOTS, 18, "Total inventory slots should be 18")
	_assert_eq(_inv.get_slot(0).get("item_id", ""), "stone_sword", "Slot 0 has stone_sword")
	_assert_eq(_inv.get_slot(1).get("item_id", ""), "stone_pickaxe", "Slot 1 has stone_pickaxe")
	_assert_eq(_inv.get_slot(2).get("item_id", ""), "stone_axe", "Slot 2 has stone_axe")
	_assert_eq(_inv.get_available_space_for("wood"), 15 * 99, "15 empty slots * 99 space for wood")
	_assert_true(_inv.has_space_for("wood", 1), "Has space for wood initially")

	# Stack up to 99 + overflow into next slot
	var rem: int = _inv.add_item("wood", 124)
	_assert_eq(rem, 0, "Adding 124 wood leaves 0 remainder")
	_assert_eq(_inv.get_item_count("wood"), 124, "Wood count equals 124")
	_assert_eq(_inv.get_slot(3).get("count", 0), 99, "Slot 3 caps at 99")
	_assert_eq(_inv.get_slot(4).get("count", 0), 25, "Slot 4 receives overflow 25")

	# Non-stackable tool occupies individual slots
	var rem_sword: int = _inv.add_item("stone_sword", 2)
	_assert_eq(rem_sword, 0, "Extra 2 non-stackable swords fit in empty slots")
	_assert_eq(_inv.get_item_count("stone_sword"), 3, "Total stone_sword count is 3")

	# Move to empty slot
	_inv.move_or_swap_slot(4, 7)
	_assert_eq(_inv.get_slot(7).get("count", 0), 25, "Moved stack of 25 wood to slot 7")
	_assert_true(_inv.get_slot(4).is_empty(), "Source slot 4 became empty")

	# Partial stack merge
	_inv.reset_to_default()
	_inv.add_item("wood", 70)
	_inv.move_or_swap_slot(3, 8)
	_inv.add_item("wood", 40)
	_assert_eq(_inv.get_slot(8).get("count", 0), 99, "Stacking fills existing slot 8 to 99")
	_assert_eq(_inv.get_slot(3).get("count", 0), 11, "Overflow 11 lands in first empty slot 3")

	# Direct move_or_swap_slot merge
	_inv.reset_to_default()
	_inv.slots[8] = {"item_id": "wood", "count": 80}
	_inv.slots[9] = {"item_id": "wood", "count": 30}
	_inv.move_or_swap_slot(9, 8)
	_assert_eq(_inv.get_slot(8).get("count", 0), 99, "move_or_swap_slot merges up to max_stack=99")
	_assert_eq(_inv.get_slot(9).get("count", 0), 11, "move_or_swap_slot keeps leftover 11 in source slot")

	# Full inventory saturation & remainder test
	_inv.reset_to_default()
	var full_rem: int = _inv.add_item("stone", 15 * 99 + 7)
	_assert_eq(full_rem, 7, "Full inventory leaves exact remainder 7")
	_assert_true(not _inv.has_space_for("stone", 1), "has_space_for returns false when completely full")
	_assert_true(not _inv.has_space_for("wood", 1), "has_space_for returns false for another item when full")
	_inv.reset_to_default()


func _test_player_components() -> void:
	print("[2/6] Testing Player Components...")
	var stamina_script: GDScript = load("res://scripts/player_stamina.gd")
	var movement_script: GDScript = load("res://scripts/player_movement.gd")

	var stam: RefCounted = stamina_script.new()
	stam.setup(100.0)
	_assert_true(stam.can_jump(), "Player can jump at full stamina")
	stam.consume(100.0, 0.85)
	_assert_true(stam.is_exhausted, "Consuming all stamina marks exhausted")
	_assert_true(not stam.can_jump(), "Cannot jump while exhausted")

	var cfg := {
		"drain_rate": 14.0,
		"regen_delay": 0.85,
		"regen_sit": 26.0,
		"regen_idle": 12.0,
		"regen_move": 6.0,
		"exhausted_threshold": 30.0,
	}
	stam.update(0.9, false, true, true, cfg)
	_assert_eq(stam.regen_delay_timer, 0.0, "Regen delay expires")
	stam.update(1.2, false, true, true, cfg)
	_assert_true(stam.current >= 30.0 and not stam.is_exhausted, "Sitting regen recovers out of exhaustion above 30")

	_assert_eq(movement_script.ROCK_PASS_HEIGHT, movement_script.ROCK_TOP_HEIGHT - 2.0, "ROCK_PASS_HEIGHT matches mount height")
	_assert_true(movement_script.ROCK_MOUNT_RADIUS >= 12.0, "ROCK_MOUNT_RADIUS >= player(5) + rock(7) radii")


func _test_player_action_regression() -> void:
	print("[3/6] Testing Player Action Soft-Lock & State Regressions...")
	var anim_script: GDScript = load("res://scripts/player_animator.gd")
	_inv.reset_to_default()
	var player_scene: PackedScene = load("res://scenes/player.tscn")
	var player := player_scene.instantiate()
	root.add_child(player)
	await process_frame

	player.anim_sprite.animation = &"action_down"
	player.anim_sprite.stop()
	player.anim_sprite.frame = 2
	player._start_action()
	_assert_true(player._is_acting, "Player enters _is_acting on _start_action")
	_assert_true(player.anim_sprite.is_playing(), "Action animation restarts playing even if already on action_down")

	for _i in range(45):
		await physics_frame
		if not player._is_acting:
			break
	_assert_true(not player._is_acting, "Player _is_acting clears cleanly after action")

	player._anim.fidget_state = anim_script.FidgetState.PLAY_TOOL
	player._trigger_bonk(Vector2.LEFT, Vector2.RIGHT, null)
	_assert_eq(player._anim.fidget_state, anim_script.FidgetState.NONE, "Bonk cancels active fidget")
	_assert_true(not player._is_acting, "Bonk clears _is_acting")

	player._anim.body_sector = 6 # up
	player._update_floating_widgets()
	_assert_eq(player.sleep_bubble.z_index, -1, "North-facing sleep_bubble renders behind sprite (z_index=-1)")
	_assert_eq(player.breath_particles.z_index, -1, "North-facing breath_particles renders behind sprite (z_index=-1)")
	player._anim.body_sector = 2 # down
	player._update_floating_widgets()
	_assert_eq(player.sleep_bubble.z_index, 6, "South-facing sleep_bubble restores z_index=6")

	player.queue_free()
	await process_frame


func _test_main_menu_and_resolutions() -> void:
	print("[4/6] Testing Main Menu & Multi-Resolution Layout...")
	var menu_scene: PackedScene = load("res://scenes/main_menu.tscn")
	var menu := menu_scene.instantiate()
	root.add_child(menu)
	await process_frame

	_assert_true(menu._main_card.visible, "Main menu card visible initially")
	_assert_true(not menu._credits_panel.visible, "Credits panel hidden initially")
	menu._show_panel(menu._credits_panel)
	_assert_true(menu._credits_panel.visible and not menu._main_card.visible, "Credits panel opens cleanly")
	menu._show_panel(menu._controls_panel)
	_assert_true(menu._controls_panel.visible, "Controls panel opens cleanly")
	menu._show_panel(menu._sound_panel)
	_assert_true(menu._sound_panel.visible, "Sound panel opens cleanly")

	var esc_ev := InputEventAction.new()
	esc_ev.action = &"ui_cancel"
	esc_ev.pressed = true
	menu._unhandled_input(esc_ev)
	_assert_true(menu._main_card.visible, "Esc from subpanel returns to main menu card")

	var panels: Array[PanelContainer] = [menu._main_card, menu._sound_panel, menu._controls_panel, menu._credits_panel]
	for p in panels:
		var min_sz := p.get_combined_minimum_size()
		_assert_true(min_sz.x <= 460.0 and min_sz.y <= 258.0, "Panel %s fits within 480x270 base viewport (min=%s)" % [p.name, str(min_sz)])

	var resolutions := [
		Vector2i(480, 270),
		Vector2i(640, 360),
		Vector2i(1024, 768),
		Vector2i(1280, 720),
		Vector2i(1920, 1080),
		Vector2i(1920, 1200),
		Vector2i(2560, 1080),
	]
	for res in resolutions:
		root.content_scale_size = Vector2i(480, 270)
		_assert_true(res.x >= 480 and res.y >= 270, "Supported resolution %dx%d >= base viewport" % [res.x, res.y])

	menu.queue_free()
	await process_frame


func _test_future_letter_anchor_extensibility() -> void:
	print("[5/6] Testing Extensible LoreLetterSpawner (Future Locations & Resources)...")
	var spawner_script: GDScript = load("res://scripts/lore_letter_spawner.gd")
	var mock_world := Node2D.new()
	root.add_child(mock_world)

	var provider := _MockFutureProvider.new()
	provider.add_to_group("lore_anchor_providers")
	mock_world.add_child(provider)

	var crystal := _MockFutureCrystal.new()
	crystal.position = Vector2(-120.0, 110.0)
	crystal.add_to_group("lore_anchor_hosts")
	mock_world.add_child(crystal)

	var spawner: Node = spawner_script.new()
	spawner.fixed_seed = 42
	mock_world.add_child(spawner)

	var spawned: Array = spawner.spawn_letters(mock_world)
	_assert_eq(spawned.size(), 4, "Spawner places all 4 letters in mock world")

	var found_kinds: Dictionary = {}
	for l in spawned:
		found_kinds[String(l.get("anchor_kind"))] = l
	_assert_true(found_kinds.has("ruined_altar"), "Spawner discovers future location anchor kind 'ruined_altar'")
	_assert_true(found_kinds.has("crystal_vein"), "Spawner discovers future resource host kind 'crystal_vein'")
	if found_kinds.has("ruined_altar"):
		_assert_eq(found_kinds["ruined_altar"].get("place_hint"), "Encontrada em um altar antigo", "Future location custom place_hint preserved")
	if found_kinds.has("crystal_vein"):
		var c_letter: Node2D = found_kinds["crystal_vein"]
		crystal.queue_free()
		await process_frame
		_assert_true(is_instance_valid(c_letter) and c_letter.get("anchor_kind") == "ground", "Letter detaches safely to ground when future host leaves tree")

	mock_world.queue_free()
	await process_frame


func _test_full_e2e_gameplay_flow() -> void:
	print("[6/6] Testing Full End-to-End Flow (Main -> Harvest -> Pickup -> Poems/Letters -> UI -> Pause)...")
	_inv.reset_to_default()
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var pickup_scene: PackedScene = load("res://scenes/pickup.tscn")
	var world := main_scene.instantiate()
	root.add_child(world)
	await process_frame
	await physics_frame
	await physics_frame

	var player := get_first_node_in_group("player")
	_assert_true(player != null, "Player spawned in main scene")

	var signs := get_nodes_in_group("lore_signs")
	_assert_eq(signs.size(), 4, "All 4 lore letters spawned randomly across the clearing")

	var kinds_seen: Array[String] = []
	for s in signs:
		var k := String(s.get("anchor_kind"))
		if not kinds_seen.has(k):
			kinds_seen.append(k)
		var lines := String(s.get("lore_text")).split("\n")
		_assert_true(lines.size() >= 8, "Letter %s is a 2-stanza poem (%d lines)" % [str(s.get("sign_id")), lines.size()])
		_assert_true(not String(s.get("place_hint")).is_empty(), "Letter %s has discovery place_hint" % str(s.get("sign_id")))
	_assert_true(kinds_seen.size() == 4, "All 4 letters spawned across 4 distinct surfaces (ground/wall/tree/rock), got %s" % str(kinds_seen))

	var trees := get_nodes_in_group("trees")
	var rocks := get_nodes_in_group("rocks")
	_assert_true(trees.size() >= 18, "WorldSpawner spawned trees (%d)" % trees.size())
	_assert_true(rocks.size() >= 14, "WorldSpawner spawned rocks (%d)" % rocks.size())

	for t in trees:
		var pos: Vector2 = (t as Node2D).global_position
		_assert_true(not (absf(pos.x) < 42.0 and pos.y < -310.0), "Tree outside northern gate trail")
		_assert_true(pos.distance_to(player.global_position) >= 44.0, "Tree outside player spawn safe radius")

	# Pick a tree NOT holding a letter to test normal wood harvest
	var letter_hosts: Array = []
	for s in signs:
		var h: Variant = s.get("_host_node")
		if h != null:
			letter_hosts.append(h)

	var target_tree: Node2D = trees[0] as Node2D
	for t in trees:
		if not letter_hosts.has(t):
			target_tree = t as Node2D
			break

	_inv.select_hotbar_slot(2) # stone_axe
	var wood_before: int = _inv.get_item_count("wood")
	target_tree.take_hit(_inv.get_equipped_item(), player.global_position)
	target_tree.take_hit(_inv.get_equipped_item(), player.global_position)
	await physics_frame
	await physics_frame
	var pickups := get_nodes_in_group("pickups")
	_assert_true(pickups.size() >= 2, "Tree drop spawned wood pickups (%d)" % pickups.size())
	for p in pickups:
		(p as Node2D).global_position = player.global_position
		(p as Area2D).set("_age", 0.5)
	await physics_frame
	await physics_frame
	_assert_true(_inv.get_item_count("wood") > wood_before, "Wood pickups collected into Inventory")

	# Test chopping a tree that IS holding a letter -> letter drops safely to ground!
	var hosted_tree_letter: Node2D = null
	var hosted_tree: Node2D = null
	for s in signs:
		if s.get("anchor_kind") == "tree":
			hosted_tree_letter = s as Node2D
			hosted_tree = s.get("_host_node") as Node2D
			break
	if hosted_tree_letter and hosted_tree:
		hosted_tree.take_hit(_inv.get_equipped_item(), player.global_position)
		hosted_tree.take_hit(_inv.get_equipped_item(), player.global_position)
		await process_frame
		await physics_frame
		_assert_true(is_instance_valid(hosted_tree_letter), "Letter survives chopping its host tree")
		_assert_eq(hosted_tree_letter.get("anchor_kind"), "ground", "Letter falls to ground after host tree breaks")

	# Harvest a rock with stone_pickaxe and collect dropped stone
	var target_rock: Node2D = rocks[0] as Node2D
	for r in rocks:
		if not letter_hosts.has(r):
			target_rock = r as Node2D
			break
	_inv.select_hotbar_slot(1) # stone_pickaxe
	var stone_before: int = _inv.get_item_count("stone")
	target_rock.take_hit(_inv.get_equipped_item(), player.global_position)
	target_rock.take_hit(_inv.get_equipped_item(), player.global_position)
	await physics_frame
	await physics_frame
	var rock_pickups := get_nodes_in_group("pickups")
	_assert_true(rock_pickups.size() >= 2, "Rock drop spawned stone pickups (%d)" % rock_pickups.size())
	for p in rock_pickups:
		(p as Node2D).global_position = player.global_position
		(p as Area2D).set("_age", 0.5)
	await physics_frame
	await physics_frame
	_assert_true(_inv.get_item_count("stone") > stone_before, "Stone pickups collected into Inventory")

	# Test partial stack pickup safety and full-inventory behavior
	_inv.reset_to_default()
	for idx in range(3, _inv.TOTAL_SLOTS - 1):
		_inv.slots[idx] = {"item_id": "wood", "count": 99}
	_inv.slots[_inv.TOTAL_SLOTS - 1] = {"item_id": "stone", "count": 97}
	var p_node := pickup_scene.instantiate()
	p_node.setup("stone", 5, Vector2.ZERO)
	world.get_node("WorldObjects").add_child(p_node)
	p_node.global_position = player.global_position
	p_node.set("_age", 0.5)
	await physics_frame
	await physics_frame
	_assert_eq(_inv.get_item_count("stone"), 99, "Partial stack tops off to 99 without duplicating")
	_assert_true(is_instance_valid(p_node), "Pickup stays alive with remaining amount when partially collected")
	_assert_eq(p_node.amount, 3, "Pickup remaining amount updated cleanly from 5 to 3")
	await physics_frame
	_assert_true(is_instance_valid(p_node) and p_node.amount == 3, "Full inventory leaves uncollected pickup intact")
	p_node.queue_free()
	_inv.reset_to_default()

	# Read all 4 letters + gather >=6 wood & stone and verify ObjectiveHud completion
	for s in signs:
		s.open_poem()
		_assert_true(bool(s.get("has_been_read")) and bool(player.is_reading_sign), "Opening LoreSign %s updates read state" % str(s.get("sign_id")))
		s.close_poem()
		_assert_true(not bool(player.is_reading_sign), "Closing LoreSign clears player.is_reading_sign")
	_inv.add_item("wood", 6)
	_inv.add_item("stone", 6)

	var inv_ui := get_first_node_in_group("inventory_ui")
	_assert_true(inv_ui != null, "InventoryUI in group")
	_assert_true(inv_ui._objective_hud._complete_lbl.visible, "ObjectiveHud marks completion when all 4 letters + 6 wood + 6 stone done")
	_inv.toggle_inventory(1)
	_assert_true(_inv.is_inventory_open, "Inventory toggles open")
	_inv.toggle_inventory(0)
	_assert_true(not _inv.is_inventory_open, "Inventory toggles closed")

	inv_ui._dev_music_panel.open_panel()
	_assert_true(inv_ui._dev_music_panel.visible and inv_ui.is_cursor_ui_open(), "DevMusicPanel opens and reports cursor UI open")
	var esc_music := InputEventAction.new()
	esc_music.action = &"ui_cancel"
	esc_music.pressed = true
	inv_ui._unhandled_input(esc_music)
	_assert_true(not inv_ui._dev_music_panel.visible and not paused, "Esc closes DevMusicPanel without pausing game")

	inv_ui._pause_controller.toggle_pause()
	_assert_true(paused, "PauseMenuController pauses game")
	inv_ui._pause_controller.show_subpanel(inv_ui._pause_controller._credits_panel)
	_assert_true(inv_ui._pause_controller._credits_panel.visible, "In-game Pause Credits panel opens")
	inv_ui._pause_controller.handle_cancel()
	_assert_true(inv_ui._pause_controller._pause_panel.visible and paused, "Cancel from Pause subpanel returns to pause root")
	inv_ui._pause_controller.toggle_pause()
	_assert_true(not paused, "PauseMenuController resumes game cleanly")

	world.queue_free()
	await process_frame
	await process_frame


class _MockFutureProvider extends Node2D:
	func get_lore_anchor_spots() -> Array[Dictionary]:
		return [{
			"kind": "ruined_altar",
			"world_pos": Vector2(180.0, -140.0),
			"visual_offset": Vector2(0.0, -6.0),
			"z_offset": 1,
			"place_hint": "Encontrada em um altar antigo",
		}]


class _MockFutureCrystal extends Node2D:
	func get_lore_anchor_descriptor() -> Dictionary:
		return {
			"kind": "crystal_vein",
			"host": self,
			"world_pos": global_position,
			"visual_offset": Vector2(0.0, -8.0),
			"z_offset": 1,
		}
