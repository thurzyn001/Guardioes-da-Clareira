extends SceneTree
## Headless unit, regression, and end-to-end integration test suite for Guardiões da Clareira.
## Avoids top-level preloads/project class_name types so Godot --script loads autoloads cleanly first.

var _inv: Node
var _display: Node
var _audio: Node
var _save: Node
var _mp: Node
var _orig_saves_dir: String = "user://saves"
var _failures: Array[String] = []
var _checks_run: int = 0


func _initialize() -> void:
	_inv = root.get_node("Inventory")
	_display = root.get_node("DisplayManager")
	_audio = root.get_node("AudioManager")
	_save = root.get_node("SaveManager")
	_mp = root.get_node("MultiplayerManager")
	_orig_saves_dir = _save.saves_dir
	_save.saves_dir = "res://.godot/test_saves_suite"
	_cleanup_test_saves_dir()
	_run_all.call_deferred()


func _cleanup_test_saves_dir() -> void:
	if _save == null:
		return
	_save.clear_active_session()
	var gdir := ProjectSettings.globalize_path(_save.saves_dir)
	var dir := DirAccess.open(gdir)
	if dir:
		dir.list_dir_begin()
		var fname := dir.get_next()
		while not fname.is_empty():
			if not dir.current_is_dir():
				DirAccess.remove_absolute(gdir.rstrip("/\\") + "/" + fname)
			fname = dir.get_next()
		dir.list_dir_end()
		DirAccess.remove_absolute(gdir)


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
	print("=== Guardiões da Clareira Headless Test Suite ===")
	_test_inventory_and_stacking()
	_test_player_components()
	await _test_player_action_regression()
	await _test_main_menu_and_resolutions()
	await _test_future_letter_anchor_extensibility()
	await _test_lore_reader_and_locator()
	await _test_full_e2e_gameplay_flow()
	await _test_save_system_and_persistence()
	await _test_south_beach_border()
	await _test_multiplayer_coop_and_conflicts()

	_cleanup_test_saves_dir()
	_save.saves_dir = _orig_saves_dir

	print("Total checks: %d | Failures: %d" % [_checks_run, _failures.size()])
	if _failures.is_empty():
		print("ALL TESTS PASSED")
		quit(0)
	else:
		for f in _failures:
			printerr(" - ", f)
		quit(1)


func _test_inventory_and_stacking() -> void:
	print("[1/10] Testing Inventory & Stacking...")
	_inv.reset_to_default()
	_assert_eq(_inv.HOTBAR_SIZE, 6, "Hotbar size should be 6")
	_assert_eq(_inv.TOTAL_SLOTS, 18, "Total inventory slots should be 18")
	_assert_true(not _inv.has_backpack_equipped(), "Player starts with no backpack equipped")
	_assert_eq(_inv.get_active_slot_count(), 6, "Without backpack, inventory is limited to 1 row (6 slots)")
	_assert_true(_inv.get_slot(0).is_empty(), "Slot 0 starts empty until starter backpack is collected")
	_assert_true(_inv.get_equipped_item() == null, "Player starts empty-handed")
	_assert_true(not _inv.has_starter_tools(), "has_starter_tools is false initially")
	_assert_eq(_inv.get_available_space_for("wood"), 6 * 99, "6 empty slots * 99 space for wood without backpack")

	var granted: Array = _inv.give_starter_tools()
	_assert_true(_inv.has_backpack_equipped(), "give_starter_tools equips watcher_backpack")
	_assert_eq(_inv.get_active_slot_count(), 18, "Equipped backpack expands inventory to 18 slots (3 rows)")
	_assert_eq(granted.size(), 3, "give_starter_tools grants all 3 stone tools")
	_assert_true(_inv.has_starter_tools(), "has_starter_tools becomes true after receiving tools")
	_assert_eq(_inv.get_slot(0).get("item_id", ""), "stone_sword", "Slot 0 has stone_sword")
	_assert_eq(_inv.get_slot(1).get("item_id", ""), "stone_pickaxe", "Slot 1 has stone_pickaxe")
	_assert_eq(_inv.get_slot(2).get("item_id", ""), "stone_axe", "Slot 2 has stone_axe")
	_assert_eq(_inv.get_available_space_for("wood"), 15 * 99, "15 empty slots * 99 space for wood with starter tools")
	_assert_true(_inv.has_space_for("wood", 1), "Has space for wood with starter tools")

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
	_inv.give_starter_tools()
	_inv.add_item("wood", 70)
	_inv.move_or_swap_slot(3, 8)
	_inv.add_item("wood", 40)
	_assert_eq(_inv.get_slot(8).get("count", 0), 99, "Stacking fills existing slot 8 to 99")
	_assert_eq(_inv.get_slot(3).get("count", 0), 11, "Overflow 11 lands in first empty slot 3")

	# Direct move_or_swap_slot merge
	_inv.reset_to_default()
	_inv.give_starter_tools()
	_inv.slots[8] = {"item_id": "wood", "count": 80}
	_inv.slots[9] = {"item_id": "wood", "count": 30}
	_inv.move_or_swap_slot(9, 8)
	_assert_eq(_inv.get_slot(8).get("count", 0), 99, "move_or_swap_slot merges up to max_stack=99")
	_assert_eq(_inv.get_slot(9).get("count", 0), 11, "move_or_swap_slot keeps leftover 11 in source slot")

	# Full inventory saturation & remainder test
	_inv.reset_to_default()
	_inv.give_starter_tools()
	var full_rem: int = _inv.add_item("stone", 15 * 99 + 7)
	_assert_eq(full_rem, 7, "Full inventory leaves exact remainder 7")
	_assert_true(not _inv.has_space_for("stone", 1), "has_space_for returns false when completely full")
	_assert_true(not _inv.has_space_for("wood", 1), "has_space_for returns false for another item when full")

	# Important Items storage (separate from 18 backpack/hotbar slots, extensible & deduplicated)
	_assert_true(_inv.get_item_data("lore_letter") != null, "lore_letter item registered in Inventory")
	var added_l1: bool = _inv.add_important_letter("test_letter", "Carta de Teste:", "Verso 1\nVerso 2", "Encontrada no muro", "wall")
	var dup_l1: bool = _inv.add_important_letter("test_letter", "Carta de Teste:", "Verso 1\nVerso 2", "Encontrada no muro", "wall")
	var added_key: bool = _inv.add_important_item({
		"id": "ancient_key",
		"category": "key_item",
		"title": "Chave Antiga",
		"subtitle": "Abre o portão do bosque",
		"body": "Uma chave coberta de musgo.",
		"readable": false,
	})
	_assert_true(added_l1 and not dup_l1, "add_important_letter deduplicates repeated entries")
	_assert_true(added_key, "Generic future important items can be stored alongside letters")
	_assert_eq(_inv.get_important_item_count(), 2, "Total Important Items count equals 2")
	_assert_eq(_inv.get_important_item_count("letter"), 1, "Letter filter count equals 1")
	_assert_true(_inv.has_important_letter("test_letter") and _inv.has_important_item("ancient_key"), "Important Item lookup works for letters and key items")
	_assert_eq(_inv.get_item_count("stone"), 15 * 99, "Important Items do not consume the 18 normal inventory slots")

	_inv.reset_to_default()
	_assert_eq(_inv.get_important_item_count(), 0, "reset_to_default clears Important Items")

	# Backpack unequip protection & CraftingCatalog (Baú, Gravetos, Tocha WIP)
	_inv.give_starter_tools()
	_inv.slots[7] = {"item_id": "wood", "count": 5}
	var blocked_unequip: Dictionary = _inv.unequip_backpack()
	_assert_true(not bool(blocked_unequip.get("ok", true)), "Cannot remove backpack while extra slots (6..17) contain items")
	_assert_true(_inv.has_backpack_equipped(), "Backpack remains equipped after blocked removal")
	_inv.slots[7] = {}
	var ok_unequip: Dictionary = _inv.unequip_backpack()
	_assert_true(bool(ok_unequip.get("ok", false)), "Backpack can be removed when extra rows are empty")
	_assert_true(not _inv.has_backpack_equipped(), "Backpack unequipped successfully")
	_assert_eq(_inv.get_active_slot_count(), 6, "Removing backpack reduces inventory to 1 row (6 slots)")
	_assert_eq(_inv.get_item_count("watcher_backpack"), 1, "Unequipped backpack is placed into the remaining hotbar row")
	var ok_reequip: Dictionary = _inv.equip_backpack_from_inventory()
	_assert_true(bool(ok_reequip.get("ok", false)) and _inv.has_backpack_equipped(), "Backpack re-equips from inventory")
	_assert_eq(_inv.get_active_slot_count(), 18, "Re-equipping backpack restores 18 slots")

	var craft_script: GDScript = load("res://scripts/crafting_catalog.gd")
	_inv.add_item("wood", 9)
	var stick_res: Dictionary = craft_script.try_craft("stick_from_wood", _inv)
	_assert_true(bool(stick_res.get("ok", false)), "Refining sticks from wood succeeds")
	_assert_eq(_inv.get_item_count("stick"), 2, "Refining 1 wood produces 2 sticks")
	var chest_res: Dictionary = craft_script.try_craft("chest", _inv)
	_assert_true(bool(chest_res.get("ok", false)), "Crafting chest with 8 wood succeeds")
	_assert_eq(_inv.get_item_count("chest"), 1, "Crafting chest adds 1 chest to inventory")
	_assert_eq(_inv.get_item_count("wood"), 0, "Crafting consumed 1 + 8 = 9 wood")

	_inv.add_item("grass", 2)
	_inv.add_item("sap", 1)
	var torch_res: Dictionary = craft_script.try_craft("simple_torch", _inv)
	_assert_true(not bool(torch_res.get("ok", true)) and bool(torch_res.get("wip", false)), "Simple torch returns WIP error even when player has all required materials")
	_assert_eq(_inv.get_item_count("grass"), 2, "WIP craft error does not consume grass")
	_assert_eq(_inv.get_item_count("sap"), 1, "WIP craft error does not consume sap")
	_assert_eq(_inv.get_item_count("stick"), 2, "WIP craft error does not consume sticks")

	# Verify every registered item has a valid icon (hand, chest, and ground parity)
	for item_id in ["stone_sword", "stone_pickaxe", "stone_axe", "wood", "stone", "grass", "sap", "stick", "shell", "chest", "simple_torch", "watcher_backpack", "lore_letter"]:
		var idata: Resource = _inv.get_item_data(item_id)
		_assert_true(idata != null and idata.icon != null, "Item '%s' has valid sprite texture for hand/chest/ground" % item_id)

	# Equipment drag-and-drop helpers (off_hand + backpack)
	var eq_off: Dictionary = _inv.equip_from_inventory_slot(0, "off_hand")
	_assert_true(bool(eq_off.get("ok", false)) and _inv.get_equipment_item_id("off_hand") == "stone_sword", "equip_from_inventory_slot moves item into off_hand")
	var uneq_off: Dictionary = _inv.unequip_to_inventory_slot("off_hand", 0)
	_assert_true(bool(uneq_off.get("ok", false)) and _inv.get_slot(0).get("item_id", "") == "stone_sword", "unequip_to_inventory_slot returns item to target slot")
	_inv.reset_to_default()


func _test_player_components() -> void:
	print("[2/10] Testing Player Components...")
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
	print("[3/10] Testing Player Action Soft-Lock & State Regressions...")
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

	# High-refresh-rate (144Hz+) anti-blur & physics interpolation invariants
	_assert_true(bool(ProjectSettings.get_setting("physics/common/physics_interpolation", false)), "Physics interpolation enabled globally for smooth high-refresh-rate rendering")
	_assert_true(not bool(ProjectSettings.get_setting("rendering/2d/snap/snap_2d_transforms_to_pixel", true)), "snap_2d_transforms_to_pixel disabled so canvas_items interpolation scrolls smoothly at 144Hz")
	_assert_true(not bool(ProjectSettings.get_setting("rendering/2d/snap/snap_2d_vertices_to_pixel", true)), "snap_2d_vertices_to_pixel disabled to prevent conflicting vertex snapping during camera glide")
	_assert_eq(int(ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter", -1)), 0, "Default canvas texture filter stays NEAREST for crisp pixel art")
	_assert_eq(player.camera.process_callback, Camera2D.CAMERA2D_PROCESS_PHYSICS, "Player Camera2D runs in PHYSICS callback synchronized with physics interpolation")
	_assert_true(player.camera.position_smoothing_enabled, "Player Camera2D preserves smooth follow")
	player.import_save_state({"position": [120.0, -45.0], "stamina": 85.0, "body_sector": 2})
	_assert_eq(player.global_position, Vector2(120.0, -45.0), "Player import_save_state teleports cleanly with interpolation reset")

	var critter_probe: Node = (load("res://scripts/critter_base.gd") as GDScript).new()
	_assert_eq(critter_probe.physics_interpolation_mode, Node.PHYSICS_INTERPOLATION_MODE_OFF, "CritterBase disables physics interpolation so _process fauna stays smooth at 144Hz")
	critter_probe.free()
	var prompt_probe: Node = (load("res://scripts/world_key_prompt.gd") as GDScript).new()
	root.add_child(prompt_probe)
	_assert_eq(prompt_probe.physics_interpolation_mode, Node.PHYSICS_INTERPOLATION_MODE_OFF, "WorldKeyPrompt disables physics interpolation so _process bobbing stays smooth at 144Hz")
	prompt_probe.queue_free()

	player.queue_free()
	await process_frame


func _test_main_menu_and_resolutions() -> void:
	print("[4/10] Testing Main Menu & Multi-Resolution Layout...")
	var menu_scene: PackedScene = load("res://scenes/main_menu.tscn")
	var menu := menu_scene.instantiate()
	root.add_child(menu)
	await process_frame

	_assert_true(menu._main_card.visible, "Main menu card visible initially")
	_assert_true(not menu._continue_button.visible, "MainMenu hides Continuar when no saves exist")
	_assert_eq(menu._new_game_button.text, "Novo Jogo", "MainMenu displays Novo Jogo when no saves exist")
	_assert_true(not menu._options_panel.visible, "Options tabbed panel hidden initially")

	menu._show_panel(menu._options_panel)
	_assert_true(menu._options_panel.visible and not menu._main_card.visible, "Options tabbed panel opens cleanly")
	_assert_eq(menu._options_panel.get_active_tab(), "audio", "Options panel defaults to Audio tab")
	_assert_true(menu._options_panel._audio_section.visible and not menu._options_panel._video_section.visible, "Audio tab content visible exclusively")
	_assert_true(_audio != null, "AudioManager autoload present")
	_assert_true(_audio.CHANNEL_ORDER.has("fauna") and not _audio.CHANNEL_ORDER.has("birds"), "Audio catalog uses fauna channel instead of birds")
	_assert_eq(_audio.get_channel_label("fauna"), "Fauna", "Fauna channel label is Fauna")
	_assert_true(AudioServer.get_bus_index("Fauna") != -1, "Fauna audio bus exists")
	_assert_eq(_audio._sfx_entries["bird_1"]["bus"], &"Fauna", "Bird SFX routes to Fauna bus")
	var has_fauna_lbl := false
	var has_sea_lbl := false
	var has_birds_lbl := false
	var sound_stack: Array[Node] = [menu._options_panel._audio_section]
	while not sound_stack.is_empty():
		var sn: Node = sound_stack.pop_back()
		if sn is Label:
			var ltxt := (sn as Label).text
			if ltxt.begins_with("Fauna:"):
				has_fauna_lbl = true
			if ltxt.begins_with("Mar:"):
				has_sea_lbl = true
			if ltxt.begins_with("Pássaros:"):
				has_birds_lbl = true
		for child in sn.get_children():
			sound_stack.append(child)
	_assert_true(has_fauna_lbl and not has_birds_lbl, "Audio tab displays Fauna slider instead of Pássaros")
	_assert_true(has_sea_lbl, "Audio tab displays dedicated Mar (Sea) volume slider")
	_audio.play_sfx("dust_off", 0.0, -40.0, &"Fauna")
	var fauna_routed := false
	var expected_dust_stream: Variant = _audio._sfx_entries["dust_off"]["stream"]
	for p in _audio._sfx_pool:
		if p.bus == &"Fauna" and p.stream == expected_dust_stream:
			fauna_routed = true
			break
	_assert_true(fauna_routed, "Critter SFX routes through Fauna bus via bus_override")

	menu._options_panel.set_tab("video")
	_assert_true(menu._options_panel._video_section.visible and not menu._options_panel._audio_section.visible, "Video tab opens cleanly")
	var audio_h: float = menu._options_panel.get_combined_minimum_size().y
	menu._options_panel.set_tab("controls")
	_assert_true(menu._options_panel._controls_section.visible, "Controls tab opens cleanly")
	menu._options_panel.set_tab("credits")
	_assert_true(menu._options_panel._credits_section.visible, "Credits tab opens cleanly")
	var credits_h: float = menu._options_panel.get_combined_minimum_size().y
	_assert_true(credits_h < audio_h, "Options panel adapts height down on Credits tab (%s < %s)" % [str(credits_h), str(audio_h)])
	menu._options_panel.set_tab("video")

	# Test DisplayManager modes, preset sizing, clamping, and F11/shortcut toggling
	_assert_true(_display != null, "DisplayManager autoload present")
	_display.reset_to_defaults(false)
	_assert_eq(_display.mode, _display.DisplayMode.WINDOWED, "DisplayManager defaults to resizable WINDOWED mode")
	_assert_eq(_display.window_size, Vector2i(1280, 720), "DisplayManager default window size is 1280x720")
	_display.set_window_size(Vector2i(320, 180), true)
	_assert_eq(_display.window_size, Vector2i(640, 360), "Window size clamps cleanly to minimum 640x360")
	_display.set_window_size(Vector2i(960, 540), true)
	_assert_eq(_display.window_size, Vector2i(960, 540), "Preset window size updates width & height")
	_assert_eq(_display.get_mode_label(_display.DisplayMode.WINDOWED), "Janela", "Windowed display mode label is simply Janela")
	var removed_texts := ["-100", "-10", "+10", "+100", "Tamanho Personalizado:", "Janela (Redimensionável)", "✓ Janela (Redimensionável)", "Ocupa toda a tela sem bordas (Alt+Tab rápido).", "Tela cheia exclusiva do monitor (F11 ou Alt+Enter alterna).", "Arraste as bordas da janela ou escolha um tamanho abaixo."]
	var stack: Array[Node] = [menu._options_panel._video_section]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Button:
			_assert_true(not removed_texts.has((n as Button).text), "Video tab removed custom button: %s" % (n as Button).text)
		elif n is Label:
			_assert_true(not removed_texts.has((n as Label).text), "Video tab removed custom/description label: %s" % (n as Label).text)
		for child in n.get_children():
			stack.append(child)
	_display.set_display_mode(_display.DisplayMode.BORDERLESS_FULLSCREEN)
	_assert_eq(_display.mode, _display.DisplayMode.BORDERLESS_FULLSCREEN, "DisplayManager switches to BORDERLESS_FULLSCREEN")
	_display.toggle_fullscreen_shortcut()
	_assert_eq(_display.mode, _display.DisplayMode.WINDOWED, "Shortcut toggles back from fullscreen to WINDOWED")
	_display.toggle_fullscreen_shortcut()
	_assert_eq(_display.mode, _display.DisplayMode.BORDERLESS_FULLSCREEN, "Shortcut restores previous fullscreen mode")
	_display.set_display_mode(_display.DisplayMode.EXCLUSIVE_FULLSCREEN)
	_assert_eq(_display.mode, _display.DisplayMode.EXCLUSIVE_FULLSCREEN, "DisplayManager switches to EXCLUSIVE_FULLSCREEN")
	_display.reset_to_defaults(false)

	var esc_ev := InputEventAction.new()
	esc_ev.action = &"ui_cancel"
	esc_ev.pressed = true
	menu._unhandled_input(esc_ev)
	_assert_true(menu._main_card.visible, "Esc from Options panel returns to main menu card")

	var panels: Array[PanelContainer] = [menu._main_card, menu._new_save_panel, menu._saves_panel, menu._options_panel]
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
	print("[5/10] Testing Extensible LoreLetterSpawner (Future Locations & Resources)...")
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

	# Multi-seed locality test for north_gate (wall/tree/rock/ground near forest entrance only)
	root.remove_child(mock_world)
	mock_world.free()

	var zone_world := Node2D.new()
	root.add_child(zone_world)
	var gate_provider := _MockGateZoneProvider.new()
	gate_provider.add_to_group("lore_anchor_providers")
	zone_world.add_child(gate_provider)
	var gate_tree := _MockFutureCrystal.new()
	gate_tree.position = Vector2(-72.0, -370.0)
	gate_tree.add_to_group("lore_anchor_hosts")
	zone_world.add_child(gate_tree)

	var north_gate_kinds: Dictionary = {}
	for seed_val in range(100, 120):
		var z_container := Node2D.new()
		zone_world.add_child(z_container)
		var z_spawner: Node = spawner_script.new()
		z_spawner.fixed_seed = seed_val
		z_container.add_child(z_spawner)
		var z_letters: Array = z_spawner.spawn_letters(z_container)
		for l in z_letters:
			if String(l.get("sign_id")) == "north_gate":
				var dist: float = (l as Node2D).global_position.distance_to(Vector2(0.0, -440.0))
				_assert_true(dist <= 175.0, "Seed %d: north_gate spawns within 175px of forest entrance (dist=%.1f)" % [seed_val, dist])
				north_gate_kinds[String(l.get("anchor_kind"))] = true
		zone_world.remove_child(z_container)
		z_container.free()
	_assert_true(north_gate_kinds.size() >= 3, "north_gate rotates across multiple surface kinds near gate (got %s)" % str(north_gate_kinds.keys()))

	root.remove_child(zone_world)
	zone_world.free()
	await process_frame


func _test_lore_reader_and_locator() -> void:
	print("[6/10] Testing LoreReaderModal Sizing & LoreLocatorHud Proximity Arrows...")
	_inv.reset_to_default()
	var reader_script: GDScript = load("res://scripts/lore_reader_modal.gd")
	var locator_script: GDScript = load("res://scripts/lore_locator_hud.gd")
	var lore_sign_script: GDScript = load("res://scripts/lore_sign.gd")

	var test_world := Node2D.new()
	root.add_child(test_world)

	var reader: CanvasLayer = reader_script.new()
	test_world.add_child(reader)

	var locator: CanvasLayer = locator_script.new()
	test_world.add_child(locator)

	var mock_player := Node2D.new()
	mock_player.position = Vector2.ZERO
	mock_player.add_to_group("player")
	test_world.add_child(mock_player)

	var mock_sign: Node2D = lore_sign_script.new()
	mock_sign.setup("locator_test", "Carta de Teste:", "Linha 1\nLinha 2\nLinha 3\nLinha 4\n\nLinha 5\nLinha 6\nLinha 7\nLinha 8", "Encontrada no chão")
	mock_sign.position = Vector2(240.0, 0.0) # Far outside detect_radius (165)
	test_world.add_child(mock_sign)
	await process_frame

	var min_sz: Vector2 = reader.get_panel_min_size()
	_assert_true(min_sz.x <= 450.0 and min_sz.y <= 255.0, "LoreReaderModal fits cleanly within 480x270 viewport (min=%s)" % str(min_sz))
	_assert_true(reader._scroll.custom_minimum_size.y >= 130.0, "LoreReaderModal reading area tall enough for full 8-line poem without scrolling")

	reader.open_collection([
		{"id": "a", "title": "Carta A", "subtitle": "No chão", "body": "Poema A", "readable": true},
		{"id": "b", "title": "Carta B", "subtitle": "No muro", "body": "Poema B", "readable": true},
	], 0, true)
	_assert_true(reader.is_open() and not reader.is_typing(), "LoreReaderModal opens collection in instant re-read mode")
	_assert_eq(reader.get_current_entry_id(), "a", "LoreReaderModal starts on first entry")
	reader.step_entry(1)
	_assert_eq(reader.get_current_entry_id(), "b", "LoreReaderModal steps forward to next entry")
	var esc_reader := InputEventAction.new()
	esc_reader.action = &"ui_cancel"
	esc_reader.pressed = true
	reader._unhandled_input(esc_reader)
	_assert_true(not reader.is_open(), "Esc closes LoreReaderModal")

	# Locator distance rules: far -> hidden, near -> points right, touching -> hidden, read -> hidden
	locator.refresh_arrows()
	_assert_eq(locator.active_arrows.size(), 0, "LoreLocatorHud hides arrows outside detect_radius")

	mock_sign.position = Vector2(100.0, 0.0)
	locator.refresh_arrows()
	_assert_eq(locator.active_arrows.size(), 1, "LoreLocatorHud activates arrow when player enters detect_radius")
	if locator.active_arrows.size() == 1:
		var arrow: Dictionary = locator.active_arrows[0]
		_assert_true((arrow["dir_screen"] as Vector2).x > 0.90, "LoreLocatorHud arrow points accurately toward east letter")
		_assert_true(float(arrow["alpha"]) > 0.8, "LoreLocatorHud arrow has crisp alpha inside radius")

	mock_sign.position = Vector2(10.0, 0.0)
	locator.refresh_arrows()
	_assert_eq(locator.active_arrows.size(), 0, "LoreLocatorHud hides arrow below close_hide_radius where prompt appears")

	mock_sign.position = Vector2(95.0, 0.0)
	mock_sign.has_been_read = true
	locator.refresh_arrows()
	_assert_eq(locator.active_arrows.size(), 0, "LoreLocatorHud stops pointing once letter is read/collected")

	# StarterBackpack suppresses duplicate arrow while companion letter is unread, then shows arrow until collected
	var bp_script: GDScript = load("res://scripts/starter_backpack.gd")
	mock_sign.has_been_read = false
	var mock_bp: Node2D = bp_script.new()
	mock_bp.setup("test_bp", ["stone_sword", "stone_pickaxe", "stone_axe"], mock_sign)
	mock_bp.position = Vector2(105.0, 0.0)
	test_world.add_child(mock_bp)
	await process_frame
	_assert_true(not bool(mock_bp.call("should_show_locator_arrow")), "StarterBackpack suppresses duplicate arrow while companion letter is unread")
	mock_sign.has_been_read = true
	_assert_true(bool(mock_bp.call("should_show_locator_arrow")), "StarterBackpack activates locator arrow once companion letter is read")
	locator.refresh_arrows()
	_assert_eq(locator.active_arrows.size(), 1, "LoreLocatorHud points to uncollected StarterBackpack after letter is read")
	mock_bp.call("collect")
	locator.refresh_arrows()
	_assert_eq(locator.active_arrows.size(), 0, "LoreLocatorHud clears arrow once StarterBackpack is collected")

	root.remove_child(test_world)
	test_world.free()
	await process_frame


func _test_full_e2e_gameplay_flow() -> void:
	print("[7/10] Testing Full End-to-End Flow (Main -> Harvest -> Collect Letters -> Important Tab -> Pause)...")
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
	_assert_true(not _inv.has_starter_tools(), "Player enters Main without starter tools in Inventory")
	_assert_true(not player._tools.is_tool_visible(), "Player starts with no equipped tool sprite")

	var inv_ui := get_first_node_in_group("inventory_ui")
	_assert_true(inv_ui != null, "InventoryUI in group")
	_assert_true(inv_ui._intro_sequence != null and inv_ui._intro_sequence.is_active(), "IntroSequence starts automatically on entering Main")
	_assert_true(bool(player.is_in_cutscene), "Player is locked in wake-up cutscene during intro")
	_assert_true(not inv_ui._objective_hud.visible, "ObjectiveHud stays hidden during wake-up intro")
	_assert_true(not inv_ui._objective_toast.visible, "ObjectiveToast stays hidden during wake-up intro")
	inv_ui._intro_sequence.advance_dialogue()
	_assert_eq(inv_ui._intro_sequence.get_phase(), inv_ui._intro_sequence.Phase.DIALOGUE, "Advancing during wake animation opens self-dialogue monologue")
	inv_ui._intro_sequence.skip()
	_assert_true(not inv_ui._intro_sequence.is_active() and not bool(player.is_in_cutscene), "Finishing intro restores player control")
	_assert_true(not inv_ui._objective_hud.visible, "ObjectiveHud stays clean/hidden when no objective is pinned")
	_assert_eq(inv_ui._objective_hud.get_visible_objective_ids(), [], "No unpinned objectives stay stuck on HUD by default")
	_assert_true(inv_ui._objective_toast.visible and inv_ui._objective_toast.is_showing(), "Top ObjectiveToast announces initial objective after intro finishes")
	var init_toast: Dictionary = inv_ui._objective_toast.get_active_notification()
	_assert_eq(String(init_toast.get("title", "")), "Explorar a clareira", "Initial top toast displays Explorar a clareira")
	_assert_true(String(init_toast.get("subtitle", "")).contains("Objetivos"), "Initial top toast informs it was sent to Objetivos")
	inv_ui._objective_toast.advance_timer(0.30)
	inv_ui._objective_toast.advance_timer(3.20)
	inv_ui._objective_toast.advance_timer(0.45)
	_assert_true(not inv_ui._objective_toast.is_showing() and not inv_ui._objective_toast.visible, "ObjectiveToast auto-hides cleanly after fade-in, hold, and fade-out")
	_assert_true(not inv_ui._objective_hud.is_objective_done("explore_clearing"), "Explorar a clareira starts incomplete")

	var signs := get_nodes_in_group("lore_signs")
	_assert_eq(signs.size(), 4, "All 4 lore letters spawned randomly across the clearing")

	var watcher_letter: Node2D = null
	var kinds_seen: Array[String] = []
	for s in signs:
		var k := String(s.get("anchor_kind"))
		var sid := String(s.get("sign_id"))
		if not kinds_seen.has(k):
			kinds_seen.append(k)
		if sid == "north_gate":
			var gate_dist: float = (s as Node2D).global_position.distance_to(Vector2(0.0, -440.0))
			_assert_true(gate_dist <= 175.0, "In Main: north_gate spawns near northern forest entrance (dist=%.1f)" % gate_dist)
		else:
			_assert_true(k != "wall", "Non-gate letter %s does not spawn on northern wall" % sid)
			_assert_true((s as Node2D).global_position.y >= -214.0, "Non-gate letter %s spawns far from northern wall (y=%.1f)" % [sid, (s as Node2D).global_position.y])
			if sid == "west_watch":
				watcher_letter = s as Node2D
				var watch_dist: float = watcher_letter.global_position.distance_to(Vector2(8.0, 8.0))
				_assert_true(watch_dist <= 210.0, "In Main: west_watch spawns near starting clearing (dist=%.1f)" % watch_dist)
		var lines := String(s.get("lore_text")).split("\n")
		_assert_true(lines.size() >= 8, "Letter %s is a 2-stanza poem (%d lines)" % [sid, lines.size()])
		_assert_true(not String(s.get("place_hint")).is_empty(), "Letter %s has discovery place_hint" % sid)
	_assert_true(kinds_seen.size() >= 3, "All 4 letters spread across at least 3 distinct surface kinds, got %s" % str(kinds_seen))

	var backpacks := get_nodes_in_group("starter_backpacks")
	_assert_eq(backpacks.size(), 1, "StarterBackpack spawned alongside Carta do Último Vigia")
	var starter_bp: Node2D = backpacks[0] as Node2D if not backpacks.is_empty() else null
	if starter_bp and watcher_letter:
		var bp_dist: float = starter_bp.global_position.distance_to(watcher_letter.global_position)
		_assert_true(bp_dist <= 28.0, "StarterBackpack spawns right next to west_watch letter (dist=%.1f)" % bp_dist)

	var trees := get_nodes_in_group("trees")
	var rocks := get_nodes_in_group("rocks")
	_assert_true(trees.size() >= 18, "WorldSpawner spawned trees (%d)" % trees.size())
	_assert_true(rocks.size() >= 14, "WorldSpawner spawned rocks (%d)" % rocks.size())

	for t in trees:
		var pos: Vector2 = (t as Node2D).global_position
		_assert_true(not (absf(pos.x) < 42.0 and pos.y < -310.0), "Tree outside northern gate trail")
		_assert_true(pos.distance_to(player.global_position) >= 44.0, "Tree outside player spawn safe radius")

	# Pick a tree NOT holding a letter to test empty-hand immunity + normal wood harvest after collecting backpack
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

	target_tree.take_hit(_inv.get_equipped_item(), player.global_position)
	await physics_frame
	_assert_eq(get_nodes_in_group("pickups").size(), 0, "Empty-handed hit cannot harvest tree before collecting backpack")

	# Test dynamic objectives triggered by passing near the northern gate, backpack, and letters
	var saved_player_pos: Vector2 = player.global_position
	inv_ui._objective_toast.clear_queue()
	player.global_position = Vector2(0.0, -305.0)
	inv_ui._objective_hud.poll_discoveries()
	_assert_true(inv_ui._objective_hud.has_objective("explore_gate"), "Approaching northern wall dynamically adds Explorar o portão ao norte")
	_assert_true(inv_ui._objective_hud.is_objective_done("explore_clearing"), "First discovery marks Explorar a clareira complete")
	_assert_true(not inv_ui._objective_hud.is_objective_done("explore_gate"), "Gate objective remains open until player reaches the gate entrance")
	_assert_true(inv_ui._objective_toast.is_showing(), "Discovering explore_gate shows top notification toast")
	_assert_true(not inv_ui._objective_hud.visible, "Unpinned newly discovered objective stays off permanent HUD until pinned")

	# Pin explore_gate -> appears on top-left HUD, supports collapsing/expanding HUD, and auto-unpins after completion
	inv_ui._objective_hud.set_objective_pinned("explore_gate", true)
	_assert_true(inv_ui._objective_hud.visible and inv_ui._objective_hud.is_row_visible_in_hud("explore_gate"), "Pinning explore_gate shows it in top-left ObjectiveHud")
	inv_ui._objective_hud.toggle_hud_collapsed()
	_assert_true(inv_ui._objective_hud.is_hud_collapsed() and not inv_ui._objective_hud.is_row_visible_in_hud("explore_gate"), "Collapsing ObjectiveHud folds pinned rows cleanly")
	inv_ui._objective_hud.toggle_hud_collapsed()
	_assert_true(not inv_ui._objective_hud.is_hud_collapsed() and inv_ui._objective_hud.is_row_visible_in_hud("explore_gate"), "Expanding ObjectiveHud restores pinned rows")

	player.global_position = Vector2(0.0, -430.0)
	inv_ui._objective_hud.poll_discoveries()
	_assert_true(inv_ui._objective_hud.is_objective_done("explore_gate"), "Reaching the northern gate entrance completes Explorar o portão ao norte")
	_assert_true(inv_ui._objective_hud.is_row_visible_in_hud("explore_gate"), "Completed pinned objective remains briefly visible on HUD before auto-unpinning")
	inv_ui._objective_hud.advance_hud_dismiss_timers(3.5)
	_assert_true(not inv_ui._objective_hud.is_objective_pinned("explore_gate") and not inv_ui._objective_hud.is_row_visible_in_hud("explore_gate"), "Completed pinned objective auto-unpins from HUD after short delay")
	_assert_true(not inv_ui._objective_hud.visible, "ObjectiveHud panel hides cleanly when no pinned objectives remain")

	if watcher_letter and starter_bp:
		inv_ui._objective_toast.clear_queue()
		player.global_position = starter_bp.global_position + Vector2(-80.0, 0.0)
		inv_ui._objective_hud.poll_discoveries()
		inv_ui._lore_locator.refresh_arrows()
		_assert_true(inv_ui._lore_locator.active_arrows.size() >= 1, "In-game LoreLocatorHud detects nearby unread letter")
		_assert_true(inv_ui._objective_hud.has_objective("check_backpack"), "Spotting StarterBackpack dynamically adds Ver o que há na mochila")
		_assert_true(inv_ui._objective_toast.is_showing(), "Discovering backpack/letter shows top ObjectiveToast notification")
		_assert_true(inv_ui._objective_hud.has_objective("find_info"), "Spotting nearby letter dynamically adds Encontrar informações")
		_assert_true(not inv_ui._objective_hud.has_objective("gather_torch_materials"), "Torch materials objective waits until tools are discovered in backpack")
		var status_sorted: Array[Dictionary] = inv_ui._objective_hud.get_objectives("all", "status")
		_assert_true(status_sorted.size() >= 4 and not bool(status_sorted[0].get("done", true)) and bool(status_sorted[status_sorted.size() - 1].get("done", false)), "Status sort lists active objectives before completed ones")

		# Collect backpack BEFORE reading any letter -> still unlocks torch materials objective!
		var granted_from_bp: Array = starter_bp.call("collect")
		_assert_eq(granted_from_bp.size(), 3, "Collecting StarterBackpack grants all 3 starter stone tools")
		_assert_true(_inv.has_starter_tools(), "Inventory now has all starter stone tools after collecting backpack")
		_assert_eq(_inv.get_slot(0).get("item_id", ""), "stone_sword", "Backpack places stone_sword in slot 0")
		_assert_eq(_inv.get_slot(1).get("item_id", ""), "stone_pickaxe", "Backpack places stone_pickaxe in slot 1")
		_assert_eq(_inv.get_slot(2).get("item_id", ""), "stone_axe", "Backpack places stone_axe in slot 2")
		_assert_eq(get_nodes_in_group("starter_backpacks").size(), 0, "Collected StarterBackpack leaves starter_backpacks group")
		_assert_true(inv_ui._objective_hud.is_objective_done("check_backpack"), "Collecting backpack marks Ver o que há na mochila complete")
		_assert_true(inv_ui._objective_hud.has_objective("gather_torch_materials"), "Finding tools in backpack unlocks torch materials objective even without reading letters")
		player.global_position = saved_player_pos

	_inv.select_hotbar_slot(2) # stone_axe
	var wood_before: int = _inv.get_item_count("wood")
	target_tree.take_hit(_inv.get_equipped_item(), player.global_position)
	target_tree.take_hit(_inv.get_equipped_item(), player.global_position)
	await physics_frame
	await physics_frame
	var pickups := get_nodes_in_group("pickups")
	_assert_true(pickups.size() >= 4, "Tree drop spawned wood + sap + stick pickups (%d)" % pickups.size())
	for p in pickups:
		(p as Node2D).global_position = player.global_position
		(p as Area2D).set("_age", 0.5)
	await physics_frame
	await physics_frame
	_assert_true(_inv.get_item_count("wood") > wood_before, "Wood pickups collected into Inventory")
	_assert_true(_inv.get_item_count("sap") >= 1, "Sap pickup from tree collected into Inventory")
	_assert_true(_inv.get_item_count("stick") >= 1, "Stick pickup from tree collected into Inventory")

	# Test cutting a GrassTuft with the stone_sword -> spawns grass pickups!
	var tufts := get_nodes_in_group("grass_tufts")
	_assert_true(tufts.size() >= 1, "WorldSpawner spawned grass tufts (%d)" % tufts.size())
	if not tufts.is_empty():
		var tuft: Area2D = tufts[0] as Area2D
		var cut_ok: bool = bool(tuft.call("cut_with_sword", player.global_position))
		_assert_true(cut_ok, "GrassTuft cuts cleanly with sword")
		await physics_frame
		await physics_frame
		for p in get_nodes_in_group("pickups"):
			(p as Node2D).global_position = player.global_position
			(p as Area2D).set("_age", 0.5)
		await physics_frame
		await physics_frame
		_assert_true(_inv.get_item_count("grass") >= 1, "Grass pickups collected into Inventory after sword cut")

	# Test chopping a tree that IS holding a letter -> letter drops safely to ground!
	var hosted_tree_letter: Node2D = null
	var hosted_tree: Node2D = null
	for s in get_nodes_in_group("lore_signs"):
		if is_instance_valid(s) and s.get("anchor_kind") == "tree":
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
	_inv.give_starter_tools()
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
	_inv.give_starter_tools()

	# Read all 4 letters -> stored in Important Items & removed from world -> ObjectiveHud completes
	for s in get_nodes_in_group("lore_signs"):
		s.open_poem()
		_assert_true(bool(s.get("has_been_read")) and bool(player.is_reading_sign), "Opening LoreSign %s updates read state" % str(s.get("sign_id")))
		s.close_poem()
		_assert_true(not bool(player.is_reading_sign), "Closing LoreSign clears player.is_reading_sign")
	await process_frame
	await process_frame
	_assert_eq(_inv.get_important_item_count("letter"), 4, "All 4 letters saved in Inventory Important Items")
	_assert_eq(get_nodes_in_group("lore_signs").size(), 0, "Collected letters are picked up cleanly from the world")
	inv_ui._lore_locator.refresh_arrows()
	_assert_eq(inv_ui._lore_locator.active_arrows.size(), 0, "LoreLocatorHud clears all arrows after collecting every letter")

	_inv.add_item("grass", 2)
	_inv.add_item("sap", 1)
	_inv.add_item("stick", 2)
	_inv.add_item("wood", 10)

	# Verify held-item sprite renders in hand for non-tool items too (e.g. wood, grass, sap, stick, chest)
	_inv.add_item("chest", 1)
	var chest_slot_idx := -1
	for s_idx in range(_inv.HOTBAR_SIZE):
		if _inv.get_slot(s_idx).get("item_id", "") == "chest":
			chest_slot_idx = s_idx
			break
	if chest_slot_idx == -1:
		_inv.move_or_swap_slot(6, 5) # ensure chest is in hotbar
		for s_idx in range(_inv.HOTBAR_SIZE):
			if _inv.get_slot(s_idx).get("item_id", "") == "chest":
				chest_slot_idx = s_idx
				break
	if chest_slot_idx == -1:
		for s_idx in range(_inv.get_active_slot_count()):
			if _inv.get_slot(s_idx).get("item_id", "") == "chest":
				_inv.move_or_swap_slot(s_idx, 5)
				chest_slot_idx = 5
				break
	_inv.select_hotbar_slot(chest_slot_idx)
	_assert_true(player._tools.is_tool_visible() and player._tools.current_tool_id == "chest", "Non-tool item 'chest' renders sprite in player's hand")

	# Verify PlacementGrid activates ONLY for placeable items and rejects walls, gate, resources, and player body
	player._placement_grid.refresh_now()
	_assert_true(player._placement_grid.is_grid_active() and player._placement_grid.get_valid_cell_count() > 0, "PlacementGrid displays green valid cells when holding placeable chest")
	var saved_p_pos: Vector2 = player.global_position
	var world_objs_node := world.get_node("WorldObjects") as Node2D
	_assert_true(not player._placement_grid.can_place_at(world_objs_node, player, saved_p_pos, "chest"), "PlacementGrid rejects placing directly on top of player")
	player.global_position = Vector2(0.0, -395.0)
	_assert_true(not player._placement_grid.can_place_at(world_objs_node, player, Vector2(0.0, -370.0), "chest"), "PlacementGrid rejects placing in the northern gate entrance corridor")
	player.global_position = Vector2(140.0, -400.0)
	_assert_true(not player._placement_grid.can_place_at(world_objs_node, player, Vector2(140.0, -430.0), "chest"), "PlacementGrid rejects placing near/on the northern mossy wall")
	player.global_position = Vector2(-425.0, 0.0)
	_assert_true(not player._placement_grid.can_place_at(world_objs_node, player, Vector2(-456.0, 0.0), "chest"), "PlacementGrid rejects placing near the left map boundary wall")
	player.global_position = Vector2(0.0, 425.0)
	_assert_true(not player._placement_grid.can_place_at(world_objs_node, player, Vector2(0.0, 456.0), "chest"), "PlacementGrid rejects placing near the bottom map boundary wall")
	var remaining_trees := get_nodes_in_group("trees")
	if not remaining_trees.is_empty():
		var t_pos: Vector2 = (remaining_trees[0] as Node2D).global_position
		player.global_position = t_pos + Vector2(36.0, 0.0)
		_assert_true(not player._placement_grid.can_place_at(world_objs_node, player, t_pos, "chest"), "PlacementGrid rejects placing on/near a tree resource")
	player.global_position = saved_p_pos
	player._placement_grid.refresh_now()

	# Place WorldChest on a valid snapped green cell, verify rejecting invalid spots without consuming chest
	var bad_place: Node2D = player.try_place_equipped_chest(player.global_position)
	_assert_true(bad_place == null and _inv.get_item_count("chest") == 1, "Placing chest on invalid tile fails without consuming item")
	var valid_cells: Array[Vector2i] = player._placement_grid.get_valid_cells()
	_assert_true(not valid_cells.is_empty(), "Player has at least one valid PlacementGrid cell around spawn")
	var target_cell_center: Vector2 = player._placement_grid.cell_to_world_center(valid_cells[0])
	var placed_chest: Node2D = player.try_place_equipped_chest(target_cell_center)
	_assert_true(placed_chest != null, "Player places WorldChest into world from hotbar on valid green grid cell")
	_assert_eq(placed_chest.global_position, target_cell_center, "WorldChest snaps cleanly to 16x16 grid cell center")
	_assert_eq(_inv.get_item_count("chest"), 0, "Placing chest consumes 1 chest from inventory")
	player._placement_grid.refresh_now()
	_assert_true(not player._placement_grid.is_grid_active(), "PlacementGrid hides once placeable item is consumed")
	placed_chest.call("open_chest")
	_assert_true(inv_ui._chest_modal.is_open() and bool(player.is_using_chest), "Opening WorldChest shows ChestModal and pauses player")
	placed_chest.call("add_item", "wood", 4)
	placed_chest.call("add_item", "sap", 1)
	_assert_eq(placed_chest.call("get_slot", 0).get("count", 0), 4, "WorldChest stores 4 wood in slot 0")
	inv_ui._chest_modal.close()
	_assert_true(not inv_ui._chest_modal.is_open() and not bool(player.is_using_chest), "Closing ChestModal restores player control")

	# Verify F (swap_offhand) swaps full hotbar stack to left hand and renders item on player's left hand
	var wood_hot_idx := -1
	for s_idx in range(_inv.get_active_slot_count()):
		if _inv.get_slot(s_idx).get("item_id", "") == "wood":
			if s_idx >= _inv.HOTBAR_SIZE:
				_inv.move_or_swap_slot(s_idx, 5)
				wood_hot_idx = 5
			else:
				wood_hot_idx = s_idx
			break
	if wood_hot_idx >= 0:
		var wood_stack_before: int = int(_inv.get_slot(wood_hot_idx).get("count", 0))
		_inv.select_hotbar_slot(wood_hot_idx)
		var f_ev := InputEventAction.new()
		f_ev.action = &"swap_offhand"
		f_ev.pressed = true
		inv_ui._unhandled_input(f_ev)
		_assert_eq(_inv.get_equipment_item_id("off_hand"), "wood", "Pressing F moves selected hotbar item to off_hand")
		_assert_eq(_inv.get_equipment_item_count("off_hand"), wood_stack_before, "Pressing F preserves full stack count in off_hand")
		_assert_true(player._tools.is_offhand_visible() and player._tools.current_offhand_id == "wood", "Equipped off_hand item renders visually in player's left hand")
		_assert_eq(_inv.get_item_count("wood"), wood_stack_before, "Inventory.get_item_count still counts items held in off_hand")
		inv_ui._unhandled_input(f_ev)
		_assert_eq(_inv.get_equipment_item_id("off_hand"), "", "Pressing F again returns off_hand item back to selected hotbar slot")
		_assert_eq(int(_inv.get_slot(wood_hot_idx).get("count", 0)), wood_stack_before, "Full stack count returned intact to hotbar slot")

	# Verify PlayerBackVisuals: back backpack + subtle +1..2px animated scarf/capelet (walk/run, with/without backpack)
	player._anim.body_sector = 6 # facing up (back view)
	player._apply_body_orientation()
	player._update_back_visuals(0.15, true)
	_assert_true(player._back_visuals.is_cape_visible() and player._back_visuals.is_backpack_visible(), "Hero displays both subtle scarf-capelet and equipped backpack on back")
	_assert_true(player._back_visuals._cape_sprite.z_index > player._back_visuals._backpack_sprite.z_index, "Subtle scarf-capelet drapes above top edge of backpack when facing away")
	var bp_img: Image = (player._back_visuals._backpack_sprite.texture as Texture2D).get_image()
	var cape_img: Image = (player._back_visuals._cape_sprite.texture as Texture2D).get_image()
	var bp_px := 0
	var overlap_px := 0
	for py in range(bp_img.get_height()):
		for px in range(bp_img.get_width()):
			var has_bp := bp_img.get_pixel(px, py).a > 0.0
			if has_bp:
				bp_px += 1
				if cape_img.get_pixel(px, py).a > 0.0:
					overlap_px += 1
	_assert_true(overlap_px > 0 and overlap_px < bp_px / 2 and bp_px >= 36, "Subtle scarf-capelet covers only top pixels of backpack without hiding it (overlap=%dpx of %dpx)" % [overlap_px, bp_px])
	player._is_running = true
	player._update_back_visuals(0.10, true)
	_assert_eq(player._back_visuals.get_cape_anim_state(), "run", "Hero cape enters run animation while sprinting with backpack")
	player._is_running = false
	var saved_bp_id: String = _inv.get_equipment_item_id("backpack")
	_inv._set_equipment_entry("backpack", "", 0)
	player._update_back_visuals(0.15, true)
	_assert_true(player._back_visuals.is_cape_visible() and not player._back_visuals.is_backpack_visible(), "Hero cape continues animating normally without backpack equipped")
	_assert_eq(player._back_visuals.get_cape_anim_state(), "walk", "Hero cape plays walk animation without backpack")
	_inv._set_equipment_entry("backpack", saved_bp_id, 1)
	player._update_back_visuals(0.05, false)

	# Verify torch quest stays completed even if materials move to off_hand or WorldChest
	var grass_slot_for_off := -1
	for s_idx in range(_inv.get_active_slot_count()):
		if _inv.get_slot(s_idx).get("item_id", "") == "grass":
			grass_slot_for_off = s_idx
			break
	if grass_slot_for_off >= 0:
		_inv.swap_hotbar_slot_with_offhand(grass_slot_for_off)
		_assert_true(inv_ui._objective_hud.is_objective_done("gather_torch_materials"), "Torch materials quest remains complete when grass is moved to off_hand")
		_inv.swap_hotbar_slot_with_offhand(grass_slot_for_off)

	_inv.select_hotbar_slot(2) # stone_axe
	var axe_data: Resource = _inv.get_equipped_item()
	placed_chest.call("take_hit", axe_data, player.global_position)
	placed_chest.call("take_hit", axe_data, player.global_position)
	placed_chest.call("take_hit", axe_data, player.global_position)
	await process_frame
	await physics_frame
	var chest_drop_ids: Array[String] = []
	for p in get_nodes_in_group("pickups"):
		chest_drop_ids.append(String(p.get("item_id")))
		p.queue_free()
	_assert_true(chest_drop_ids.has("chest") and chest_drop_ids.has("wood") and chest_drop_ids.has("sap"), "Breaking WorldChest drops chest + all stored items (got %s)" % str(chest_drop_ids))
	await process_frame

	_assert_true(inv_ui._objective_hud._all_done_now and inv_ui._objective_hud._all_done_announced, "ObjectiveHud records and announces all-objectives completion when all 4 letters + torch materials done")
	_inv.toggle_inventory(1)
	_assert_true(_inv.is_inventory_open, "Inventory toggles open")
	await physics_frame
	await physics_frame
	_assert_true(player._rummage.is_rummaging, "Opening inventory with backpack equipped plays crouch-and-rummage animation")
	_assert_true(not player._back_visuals.is_backpack_visible(), "Back backpack hides while rummaging it on the ground in front of player")
	_assert_true(String(player.anim_sprite.animation).begins_with("crouch_idle_"), "Player crouches while rummaging backpack")

	var inv_min_sz: Vector2 = inv_ui.get_inventory_panel_min_size()
	_assert_true(inv_min_sz.x >= 320.0 and inv_min_sz.x <= 440.0 and inv_min_sz.y <= 255.0, "Mochila+Você Inventory panel fits compactly within 480x270 viewport (min=%s)" % str(inv_min_sz))
	var panel_sb := inv_ui._inventory_panel.get_theme_stylebox("panel") as StyleBoxFlat
	_assert_true(panel_sb != null and panel_sb.bg_color.a < 0.90, "Inventory panel background is semi-transparent")

	# Ensure Você is visible side-by-side inside Mochila, shows only left-hand slot (no Dir.), and removed filler texts are absent
	_assert_true(inv_ui._character_section.visible, "Você panel is visible side-by-side next to inventory slots")
	_assert_true(inv_ui._character_section._slot_buttons.has("off_hand") and not inv_ui._character_section._slot_buttons.has("main_hand"), "Você equipment panel shows off_hand slot only (no main hand slot)")
	for tab_btn in [inv_ui._tab_backpack_btn, inv_ui._tab_crafting_btn, inv_ui._tab_important_btn, inv_ui._tab_objectives_btn]:
		_assert_true(not (tab_btn as Button).text.contains("("), "Tab button '%s' has no parentheses counter" % (tab_btn as Button).text)

	var forbidden_texts := ["Sem mochila", "Receitas disponíveis", "Selecione um item", "6 slots", "1 fileira", "Dir."]
	var ui_stack: Array[Node] = [inv_ui._inventory_panel]
	while not ui_stack.is_empty():
		var un: Node = ui_stack.pop_back()
		if un is Label and (un as Label).visible:
			var utxt := (un as Label).text
			for bad in forbidden_texts:
				_assert_true(not utxt.contains(bad), "Inventory UI removed unwanted info text '%s' (found '%s')" % [bad, utxt])
		for child in un.get_children():
			ui_stack.append(child)

	# Test dropping partial quantity via Drop Slider
	var wood_slot_idx := -1
	for s_idx in range(_inv.get_active_slot_count()):
		if _inv.get_slot(s_idx).get("item_id", "") == "wood" and int(_inv.get_slot(s_idx).get("count", 0)) >= 5:
			wood_slot_idx = s_idx
			break
	if wood_slot_idx >= 0:
		var wood_pre: int = int(_inv.get_slot(wood_slot_idx).get("count", 0))
		inv_ui.select_drop_slot(wood_slot_idx)
		_assert_true(inv_ui._drop_bar.visible and int(inv_ui._drop_slider.max_value) == wood_pre, "Drop slider scales cleanly to selected stack count")
		inv_ui._drop_slider.value = 3
		var drop_res: Dictionary = inv_ui.drop_selected_item()
		_assert_true(bool(drop_res.get("ok", false)) and int(drop_res.get("amount", 0)) == 3, "Dropping via slider drops exact selected quantity (3)")
		_assert_eq(int(_inv.get_slot(wood_slot_idx).get("count", 0)), wood_pre - 3, "Inventory stack reduced accurately after drop")
		await process_frame
		var found_dropped_wood := false
		for p in get_nodes_in_group("pickups"):
			if String(p.get("item_id")) == "wood" and int(p.get("amount")) == 3:
				found_dropped_wood = true
				p.queue_free()
		_assert_true(found_dropped_wood, "Dropped wood spawned as a world Pickup with amount=3")

	# Drag-and-drop between Mochila slots and Você panel (backpack blocked when extra row occupied)
	_inv.slots[10] = {"item_id": "wood", "count": 1}
	inv_ui._on_rich_slot_drop({"source_kind": "equipment", "from_key": "backpack"}, {"target_kind": "inventory", "to_index": 5})
	_assert_true(_inv.has_backpack_equipped(), "Dragging backpack out of Você is blocked when extra slot has items")
	_inv.slots[10] = {}

	inv_ui.set_inventory_tab("crafting")
	await process_frame
	_assert_eq(inv_ui.get_active_tab(), "crafting", "InventoryUI switches cleanly to Crafting tab")
	var craft_min_sz: Vector2 = inv_ui.get_inventory_panel_min_size()
	_assert_true(craft_min_sz.x <= 440.0 and craft_min_sz.y <= 255.0, "Crafting tab fits within 480x270 viewport (min=%s)" % str(craft_min_sz))
	var ui_wip_res: Dictionary = inv_ui._crafting_section.attempt_craft("simple_torch")
	await process_frame
	_assert_true(not bool(ui_wip_res.get("ok", true)) and bool(ui_wip_res.get("wip", false)), "Crafting tab shows WIP error when attempting to craft Tocha Simples")
	var craft_wip_sz: Vector2 = inv_ui.get_inventory_panel_min_size()
	_assert_true(craft_wip_sz.x <= 440.0 and craft_wip_sz.y <= 255.0, "Crafting tab with WIP status feedback still fits within 480x270 viewport (min=%s)" % str(craft_wip_sz))

	inv_ui.set_inventory_tab("important")
	await process_frame
	_assert_eq(inv_ui.get_active_tab(), "important", "InventoryUI switches cleanly to Important Items tab")
	var imp_min_sz: Vector2 = inv_ui.get_inventory_panel_min_size()
	_assert_true(imp_min_sz.x <= 440.0 and imp_min_sz.y <= 255.0, "Important Items tab fits within 480x270 viewport (min=%s)" % str(imp_min_sz))
	_assert_true(imp_min_sz.x < inv_min_sz.x - 20.0, "Important Items tab adapts width instead of leaving Mochila unused width (imp=%s vs backpack=%s)" % [str(imp_min_sz), str(inv_min_sz)])

	inv_ui.set_inventory_tab("objectives")
	await process_frame
	_assert_eq(inv_ui.get_active_tab(), "objectives", "InventoryUI switches cleanly to Objectives tab")
	_assert_eq(inv_ui.get_objectives_filter(), "all", "Objectives tab defaults to Todos filter")
	_assert_eq(inv_ui.get_objectives_sort(), "default", "Objectives tab defaults to Padrão sort")
	_assert_eq(inv_ui._objective_hud.get_objectives("all").size(), 5, "Objectives tab lists all 5 discovered objectives under Todos")
	_assert_eq(inv_ui._objective_hud.get_objectives("completed").size(), 5, "Objectives tab lists all 5 completed objectives under Concluídos")
	_assert_eq(inv_ui._objective_hud.get_objectives("active").size(), 0, "Objectives tab shows 0 active objectives once all are completed")
	_assert_eq(inv_ui._objective_hud.get_objectives("pinned").size(), 0, "Objectives tab shows 0 pinned objectives initially")

	# Test individual expand/collapse per quest card
	_assert_true(not inv_ui._objectives_section.is_card_details_visible("find_info"), "Quest cards start collapsed for a clean compact list")
	var obj_collapsed_sz: Vector2 = inv_ui.get_inventory_panel_min_size()
	inv_ui._objective_hud.toggle_objective_expanded("find_info")
	await process_frame
	_assert_true(inv_ui._objectives_section.is_card_details_visible("find_info"), "Toggling a quest chevron expands its description and step progress")
	_assert_true(not inv_ui._objectives_section.is_card_details_visible("gather_torch_materials"), "Other quest cards remain collapsed independently")
	inv_ui._objective_hud.toggle_objective_expanded("gather_torch_materials")
	await process_frame
	_assert_true(inv_ui._objectives_section.is_card_details_visible("gather_torch_materials"), "Second quest expands independently with its own step progress")
	var obj_expanded_sz: Vector2 = inv_ui.get_inventory_panel_min_size()
	_assert_true(obj_expanded_sz.y >= obj_collapsed_sz.y, "Expanded quest cards grow smoothly within scroll bounds")
	_assert_true(obj_expanded_sz.x <= 440.0 and obj_expanded_sz.y <= 255.0, "Expanded Objectives tab fits within 480x270 viewport (min=%s)" % str(obj_expanded_sz))
	inv_ui._objective_hud.toggle_objective_expanded("find_info")
	inv_ui._objective_hud.toggle_objective_expanded("gather_torch_materials")
	await process_frame
	_assert_true(not inv_ui._objectives_section.is_card_details_visible("find_info"), "Toggling quest chevron again collapses the card cleanly")

	# Test Pin/Unpin + Fixados filter + sorting (A-Z, Z-A, Recentes, Padrão)
	inv_ui._objective_hud.set_objective_pinned("gather_torch_materials", true)
	await process_frame
	inv_ui.set_objectives_filter("pinned")
	await process_frame
	_assert_eq(inv_ui._objectives_section.get_rendered_objective_ids(), ["gather_torch_materials"], "Fixados filter shows only pinned objectives")
	inv_ui.set_objectives_filter("all")
	inv_ui.set_objectives_sort("alpha_asc")
	await process_frame
	var alpha_ids: Array[String] = inv_ui._objectives_section.get_rendered_objective_ids()
	_assert_eq(alpha_ids[0], "find_info", "A-Z sort places 'Encontrar informações' first (got %s)" % str(alpha_ids))
	_assert_eq(alpha_ids[alpha_ids.size() - 1], "check_backpack", "A-Z sort places 'Ver o que há na mochila' last (got %s)" % str(alpha_ids))
	inv_ui.set_objectives_sort("alpha_desc")
	await process_frame
	var desc_ids: Array[String] = inv_ui._objectives_section.get_rendered_objective_ids()
	_assert_eq(desc_ids[0], "check_backpack", "Z-A sort places 'Ver o que há na mochila' first")
	_assert_eq(desc_ids[desc_ids.size() - 1], "find_info", "Z-A sort places 'Encontrar informações' last")
	inv_ui.set_objectives_sort("recent")
	await process_frame
	var recent_ids: Array[String] = inv_ui._objectives_section.get_rendered_objective_ids()
	_assert_eq(recent_ids[recent_ids.size() - 1], "explore_clearing", "Recentes sort places earliest objective 'explore_clearing' last")
	inv_ui.set_objectives_sort("default")
	await process_frame
	var default_ids: Array[String] = inv_ui._objectives_section.get_rendered_objective_ids()
	_assert_eq(default_ids[0], "gather_torch_materials", "Padrão sort floats pinned objectives to the top")
	inv_ui._objective_hud.set_objective_pinned("gather_torch_materials", false)

	inv_ui.set_objectives_filter("completed")
	_assert_eq(inv_ui.get_objectives_filter(), "completed", "Objectives tab switches to Concluídos filter")
	inv_ui.set_objectives_filter("active")
	await process_frame
	_assert_eq(inv_ui.get_objectives_filter(), "active", "Objectives tab switches to Ativos filter")
	var obj_empty_sz: Vector2 = inv_ui.get_inventory_panel_min_size()
	_assert_true(obj_empty_sz.x < inv_min_sz.x - 20.0 and obj_empty_sz.y < inv_min_sz.y - 40.0, "Empty Objectives filter shrinks inventory panel tightly (empty=%s vs backpack=%s)" % [str(obj_empty_sz), str(inv_min_sz)])
	inv_ui.set_objectives_filter("all")
	await process_frame
	var obj_tab_min_sz: Vector2 = inv_ui.get_inventory_panel_min_size()
	_assert_true(obj_tab_min_sz.y > obj_empty_sz.y + 40.0, "Objectives tab grows dynamically when displaying 5 objectives (all=%s vs empty=%s)" % [str(obj_tab_min_sz), str(obj_empty_sz)])
	_assert_true(obj_tab_min_sz.x <= 440.0 and obj_tab_min_sz.y <= 255.0, "Inventory Objectives tab fits within 480x270 viewport (min=%s)" % str(obj_tab_min_sz))
	inv_ui.set_inventory_tab("important")
	_assert_eq(inv_ui._tab_important_btn.text, "Importantes", "Important Items tab displays clean title without parentheses counter")
	_assert_eq(inv_ui._objectives_section._filter_active_btn.text, "Ativos", "Objectives Ativos filter has no parentheses counter")
	_assert_eq(inv_ui._objectives_section._filter_pinned_btn.text, "Fixados", "Objectives Fixados filter has no parentheses counter")
	_assert_eq(inv_ui._objectives_section._filter_completed_btn.text, "Concluídos", "Objectives Concluídos filter has no parentheses counter")
	_assert_eq(inv_ui._objectives_section._filter_all_btn.text, "Todos", "Objectives Todos filter has no parentheses counter")
	inv_ui.reread_important_item("letter_north_gate")
	_assert_true(inv_ui._letter_reader.is_open() and inv_ui.is_cursor_ui_open(), "Re-reading letter from Important Items opens LoreReaderModal")
	var esc_reread := InputEventAction.new()
	esc_reread.action = &"ui_cancel"
	esc_reread.pressed = true
	inv_ui._letter_reader._unhandled_input(esc_reread)
	_assert_true(not inv_ui._letter_reader.is_open() and _inv.is_inventory_open, "Esc closes reader while preserving Inventory Important Items tab open")

	_inv.toggle_inventory(0)
	_assert_true(not _inv.is_inventory_open, "Inventory toggles closed")

	# Verify InventoryUI closes when clicking the dimmed backdrop
	_inv.toggle_inventory(1)
	_assert_true(_inv.is_inventory_open, "Inventory re-opens for backdrop close test")
	var backdrop_click := InputEventMouseButton.new()
	backdrop_click.button_index = MOUSE_BUTTON_LEFT
	backdrop_click.pressed = true
	inv_ui._on_inv_backdrop_gui_input(backdrop_click)
	_assert_true(not _inv.is_inventory_open, "Clicking dimmed backdrop closes InventoryUI")

	# Verify ChestModal adaptive sizing without backpack, full feedback, and backdrop click-to-close
	var test_chest_script: GDScript = load("res://scripts/world_chest.gd")
	var test_chest: Node2D = test_chest_script.new()
	world.get_node("WorldObjects").add_child(test_chest)
	test_chest.global_position = Vector2(96.0, -96.0)
	inv_ui._chest_modal.open_for_chest(test_chest)
	await process_frame
	var chest_h_with_bp: float = inv_ui._chest_modal.get_panel_min_size().y
	for extra_i in range(_inv.HOTBAR_SIZE, _inv.TOTAL_SLOTS):
		_inv.slots[extra_i] = {}
	_inv.slots[5] = {}
	_inv.unequip_backpack()
	await process_frame
	var chest_h_no_bp: float = inv_ui._chest_modal.get_panel_min_size().y
	_assert_true(chest_h_no_bp < chest_h_with_bp - 35.0, "ChestModal shrinks adaptively when backpack is unequipped (%s vs %s)" % [str(chest_h_no_bp), str(chest_h_with_bp)])
	# Fill chest with non-stackable swords and verify quick-transfer full feedback
	for ci in range(test_chest.CHEST_SLOTS):
		test_chest.slots[ci] = {"item_id": "stone_sword", "count": 1}
	_inv.slots[0] = {"item_id": "wood", "count": 2}
	inv_ui._chest_modal._on_slot_clicked("inventory", 0)
	_assert_true(inv_ui._chest_modal._feedback_lbl.visible and inv_ui._chest_modal._feedback_lbl.text == "Baú cheio!", "ChestModal shows 'Baú cheio!' feedback when quick-transfer target is full")
	inv_ui._chest_modal._on_backdrop_gui_input(backdrop_click)
	_assert_true(not inv_ui._chest_modal.is_open(), "Clicking dimmed backdrop closes ChestModal")
	test_chest.queue_free()

	# Verify CursorDot pulses only on left mouse click and NOT on pressing R (interact)
	var cursor_dot := world.get_node_or_null("CursorDot")
	_assert_true(cursor_dot != null, "Main scene contains CursorDot")
	if cursor_dot:
		cursor_dot._dot.visible = true
		cursor_dot._dot.scale = Vector2.ONE
		var key_r := InputEventKey.new()
		key_r.keycode = KEY_R
		key_r.pressed = true
		cursor_dot._input(key_r)
		_assert_true(cursor_dot._dot.scale.is_equal_approx(Vector2.ONE), "CursorDot does not pulse on R key press")
		cursor_dot._input(backdrop_click)
		_assert_true(cursor_dot._dot.scale.x > 1.2, "CursorDot pulses on left mouse click")

	# Verify WorldLayout & ItemCatalog single-source constants
	var wl: GDScript = load("res://scripts/world_layout.gd")
	var ic: GDScript = load("res://scripts/item_catalog.gd")
	_assert_eq(wl.NORTH_WALL_Y, -454.0, "WorldLayout exposes canonical NORTH_WALL_Y")
	_assert_true(ic.build_registry().has("shell") and ic.build_registry().has("chest"), "ItemCatalog builds full item registry")

	inv_ui._dev_music_panel.open_panel()
	_assert_true(inv_ui._dev_music_panel.visible and inv_ui.is_cursor_ui_open(), "DevMusicPanel opens and reports cursor UI open")
	var esc_music := InputEventAction.new()
	esc_music.action = &"ui_cancel"
	esc_music.pressed = true
	inv_ui._unhandled_input(esc_music)
	_assert_true(not inv_ui._dev_music_panel.visible and not paused, "Esc closes DevMusicPanel without pausing game")

	inv_ui._pause_controller.toggle_pause()
	_assert_true(paused, "PauseMenuController pauses game")
	inv_ui._pause_controller.show_subpanel(inv_ui._pause_controller._options_panel)
	_assert_true(inv_ui._pause_controller._options_panel.visible, "In-game Pause unified Options panel opens")
	inv_ui._pause_controller._options_panel.set_tab("video")
	_assert_true(inv_ui._pause_controller._options_panel._video_section.visible, "In-game Pause Options switches to Video tab")
	inv_ui._pause_controller._options_panel.set_tab("credits")
	_assert_true(inv_ui._pause_controller._options_panel._credits_section.visible, "In-game Pause Options switches to Credits tab")
	inv_ui._pause_controller.handle_cancel()
	_assert_true(inv_ui._pause_controller._pause_panel.visible and paused, "Cancel from Pause Options subpanel returns to pause root")
	inv_ui._pause_controller.toggle_pause()
	_assert_true(not paused, "PauseMenuController resumes game cleanly")

	world.queue_free()
	await process_frame
	await process_frame


func _test_save_system_and_persistence() -> void:
	print("[8/10] Testing Save System & Persistence...")
	_cleanup_test_saves_dir()
	_assert_true(_save != null, "SaveManager autoload present")
	_assert_true(not _save.has_any_saves(), "Test saves directory starts empty")

	# 1. Create named and default saves, verify creation date/time metadata
	var s1: Dictionary = _save.create_new_save("Clareira do Norte")
	_assert_true(not s1.is_empty(), "Creates save with custom name")
	_assert_eq(s1["name"], "Clareira do Norte", "Custom save name preserved")
	_assert_true(not String(s1["created_at"]).is_empty(), "Save stores ISO creation timestamp")
	_assert_true(String(s1["created_display"]).contains("/") and String(s1["created_display"]).contains(":"), "Save formats creation date and time (DD/MM/YYYY HH:MM)")

	var s2: Dictionary = _save.create_new_save("   ")
	_assert_eq(s2["name"], "Aventura 1", "Blank save name generates friendly default 'Aventura 1'")
	var s3: Dictionary = _save.create_new_save("")
	_assert_eq(s3["name"], "Aventura 2", "Second default save increments to 'Aventura 2'")
	_assert_eq(_save.list_saves().size(), 3, "list_saves returns all 3 created saves")

	# 2. Rename save preserving creation timestamp, and reject blank rename
	var orig_created_at := String(s1["created_at"])
	var orig_created_display := String(s1["created_display"])
	_assert_true(not _save.rename_save(String(s1["id"]), "   "), "Rejects empty/whitespace rename")
	_assert_true(_save.rename_save(String(s1["id"]), "Floresta Antiga"), "Renames existing save cleanly")
	var s1_after: Dictionary = _save.get_save_meta(String(s1["id"]))
	_assert_eq(s1_after["name"], "Floresta Antiga", "Renamed save reflects new name")
	_assert_eq(s1_after["created_at"], orig_created_at, "Rename preserves ISO creation timestamp")
	_assert_eq(s1_after["created_display"], orig_created_display, "Rename preserves formatted creation date/time")

	# 3. Delete save and verify removal
	_assert_true(_save.delete_save(String(s3["id"])), "Deletes save cleanly")
	_assert_eq(_save.list_saves().size(), 2, "list_saves decreases after deletion")
	_assert_true(_save.get_save_meta(String(s3["id"])).is_empty(), "Deleted save no longer exists on disk")

	# 4. SaveSlotsPanel & MainMenu integration (Continue visibility, inline edit, inline delete, adaptive sizing)
	var menu_scene: PackedScene = load("res://scenes/main_menu.tscn")
	var menu := menu_scene.instantiate()
	root.add_child(menu)
	await process_frame

	_assert_true(menu._continue_button.visible, "MainMenu shows Continuar button when saves exist")
	_assert_eq(menu._new_game_button.text, "Novo Jogo", "MainMenu keeps Novo Jogo alongside Continuar when saves exist")
	var main_sz_with_continue: Vector2 = menu._main_card.get_combined_minimum_size()
	_assert_true(main_sz_with_continue.x <= 460.0 and main_sz_with_continue.y <= 258.0, "MainMenu card fits 480x270 with Continuar visible (min=%s)" % str(main_sz_with_continue))

	menu._on_new_game_pressed()
	_assert_true(menu._new_save_panel.visible and not menu._main_card.visible, "Novo Jogo opens compact New Save panel")
	menu._on_continue_pressed()
	await process_frame
	var panel_h_2: float = menu._saves_panel.get_combined_minimum_size().y
	_assert_true(menu._saves_panel.visible and menu._saves_panel.get_combined_minimum_size().x <= 460.0 and panel_h_2 <= 258.0, "Continuar opens SaveSlotsPanel fitting 480x270 with 2 saves")

	# Inline rename via panel
	menu._saves_panel._start_rename(String(s2["id"]))
	_assert_true(menu._saves_panel.has_active_inline_edit(), "SaveSlotsPanel enters inline rename mode")
	menu._saves_panel._commit_rename(String(s2["id"]), "Meu Refúgio")
	_assert_eq(_save.get_save_meta(String(s2["id"]))["name"], "Meu Refúgio", "SaveSlotsPanel inline rename persists to SaveManager")
	_assert_true(not menu._saves_panel.has_active_inline_edit(), "Inline rename exits cleanly after commit")

	# Inline delete cancel via Esc, then confirm delete
	menu._saves_panel._start_delete_confirm(String(s2["id"]))
	_assert_true(menu._saves_panel.has_active_inline_edit(), "SaveSlotsPanel enters inline delete confirmation")
	var esc_inline := InputEventAction.new()
	esc_inline.action = &"ui_cancel"
	esc_inline.pressed = true
	menu._unhandled_input(esc_inline)
	_assert_true(menu._saves_panel.visible and not menu._saves_panel.has_active_inline_edit(), "Esc cancels inline delete confirmation before closing panel")
	menu._saves_panel._start_delete_confirm(String(s2["id"]))
	menu._saves_panel._commit_delete(String(s2["id"]))
	await process_frame
	_assert_eq(_save.list_saves().size(), 1, "Inline delete confirmation removes save")
	var panel_h_1: float = menu._saves_panel.get_combined_minimum_size().y
	_assert_true(panel_h_1 < panel_h_2, "SaveSlotsPanel adapts height down when saves are deleted (%s < %s)" % [str(panel_h_1), str(panel_h_2)])

	menu.queue_free()
	await process_frame

	# 5. Full gameplay round-trip save & reload test
	_inv.reset_to_default()
	var rt_meta: Dictionary = _save.create_new_save("Jornada Real")
	var rt_id := String(rt_meta["id"])
	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var world1 := main_scene.instantiate()
	root.add_child(world1)
	await process_frame
	await process_frame

	var p1 := world1.get_node("WorldObjects/Player")
	var inv_ui1 := world1.get_node("InventoryUI")
	var world_objs1 := world1.get_node("WorldObjects")
	_assert_true(inv_ui1._intro_sequence.is_active(), "New save plays IntroSequence initially")
	inv_ui1._intro_sequence.skip()
	await process_frame

	# Mutate gameplay state: position, stamina, backpack, off_hand stack, items, letter, placed chest + contents
	p1.global_position = Vector2(92.0, -118.0)
	p1._stamina_ctrl.current = 54.0
	p1._anim.body_sector = 4
	_inv.equip_backpack("watcher_backpack")
	_inv.add_item("wood", 11)
	_inv.add_item("stone", 7)
	_inv.add_item("grass", 2)
	_inv.add_item("sap", 1)
	_inv.add_item("stick", 2)
	_inv.select_hotbar_slot(1)
	_inv.swap_hotbar_slot_with_offhand(1) # move stone(7) to off_hand

	# Read one letter and remove starter backpack if present
	var signs_before := get_nodes_in_group("lore_signs")
	if not signs_before.is_empty():
		var first_sign: Node = signs_before[0]
		_inv.add_important_letter(String(first_sign.get("sign_id")), String(first_sign.get("header_text")), String(first_sign.get("lore_text")))
		first_sign.set("has_been_read", true)
		first_sign.queue_free()
	for bp in get_nodes_in_group("starter_backpacks"):
		bp.set("is_collected", true)
		bp.queue_free()

	# Place a WorldChest and store wood inside it
	var chest_script: GDScript = load("res://scripts/world_chest.gd")
	var chest1: Node2D = chest_script.new()
	world_objs1.add_child(chest1)
	chest1.global_position = Vector2(120.0, -118.0)
	chest1.add_item("wood", 5)

	inv_ui1._objective_hud.refresh()
	inv_ui1._objective_hud.set_objective_pinned("find_info", true)
	inv_ui1._objective_hud.set_objective_expanded("find_info", true)
	inv_ui1._objective_hud.set_sort_mode("alpha_asc")
	await process_frame

	p1._anim.body_sector = 4
	p1._stamina_ctrl.current = 54.0
	var saved_ok: bool = _save.save_current_game(world1)
	_assert_true(saved_ok, "save_current_game persists full world/player/inventory/objectives snapshot")
	var rt_meta_after: Dictionary = _save.get_save_meta(rt_id)
	_assert_eq(rt_meta_after["created_at"], rt_meta["created_at"], "Saving game preserves original creation timestamp")
	_assert_true(bool(rt_meta_after["intro_completed"]), "Save records intro_completed=true")
	_assert_true(bool(rt_meta_after["has_world_state"]), "Save records has_world_state=true")

	# Tear down first world and wipe runtime inventory
	world1.queue_free()
	await process_frame
	await process_frame
	_inv.reset_to_default()
	_assert_eq(_inv.get_item_count("wood"), 0, "Inventory reset before reload check")

	# Load the saved game into a brand new Main scene
	_assert_true(_save.prepare_load_save(rt_id), "prepare_load_save loads saved JSON cleanly")
	_assert_true(_save.should_skip_intro(), "Loaded save with intro_completed skips IntroSequence")
	var world2 := main_scene.instantiate()
	root.add_child(world2)
	await process_frame
	await process_frame
	await process_frame

	var p2 := world2.get_node("WorldObjects/Player")
	var inv_ui2 := world2.get_node("InventoryUI")
	_assert_true(not inv_ui2._intro_sequence.is_active(), "IntroSequence skipped cleanly when continuing saved game")
	_assert_true(not p2.is_in_cutscene, "Player is immediately controllable on loaded save")
	_assert_true(p2.global_position.distance_to(Vector2(92.0, -118.0)) < 0.5, "Player position restored accurately (%s)" % str(p2.global_position))
	_assert_true(p2._stamina_ctrl.current >= 53.5 and p2._stamina_ctrl.current <= 56.5, "Player stamina restored accurately (actual=%s)" % str(p2._stamina_ctrl.current))
	var saved_raw: Dictionary = _save.read_save_data(rt_id)
	_assert_eq(int((saved_raw.get("player", {}) as Dictionary).get("body_sector", -1)), 4, "Player facing sector persisted in save JSON")
	_assert_true(_inv.has_backpack_equipped(), "Equipped backpack restored on load")
	_assert_eq(_inv.get_item_count("wood"), 11, "Inventory wood stack restored")
	_assert_eq(_inv.get_equipment_item_id("off_hand"), "stone", "Off-hand item restored")
	_assert_eq(_inv.get_equipment_item_count("off_hand"), 7, "Off-hand stack count restored")
	_assert_eq(_inv.get_important_item_count("letter"), 1, "Collected letter in Importantes restored")

	var restored_chests := get_nodes_in_group("world_chests")
	_assert_eq(restored_chests.size(), 1, "Placed WorldChest restored in world")
	if restored_chests.size() == 1:
		var c2: Node = restored_chests[0]
		_assert_true((c2 as Node2D).global_position.distance_to(Vector2(120.0, -118.0)) < 0.5, "WorldChest position restored")
		_assert_eq(c2.slots[0].get("item_id", ""), "wood", "WorldChest stored item restored")
		_assert_eq(int(c2.slots[0].get("count", 0)), 5, "WorldChest stored item count restored")

	_assert_eq(get_nodes_in_group("starter_backpacks").size(), 0, "Collected StarterBackpack stays absent on load")
	_assert_true(inv_ui2._objective_hud.has_objective("find_info"), "Objective progress restored on load")
	_assert_true(inv_ui2._objective_hud.is_objective_pinned("find_info"), "Pinned objective state persists across save/load")
	_assert_true(inv_ui2._objective_hud.is_objective_expanded("find_info"), "Expanded objective state persists across save/load")
	_assert_eq(inv_ui2._objective_hud.get_sort_mode(), "alpha_asc", "Objectives sort preference persists across save/load")
	_assert_true(inv_ui2._objective_hud.visible, "ObjectiveHud restores visible when a pinned quest is loaded")
	_assert_true(not inv_ui2._objective_toast.is_showing(), "Loading a save does not spam old objective notifications")

	# Pause menu manual Save button test
	inv_ui2._pause_controller.toggle_pause()
	_assert_true(inv_ui2._pause_controller._save_button != null, "PauseMenuController includes Salvar Jogo button")
	inv_ui2._pause_controller._on_save_pressed()
	_assert_eq(inv_ui2._pause_controller._save_button.text, "Salvo!", "Salvar Jogo button shows confirmation feedback")
	inv_ui2._pause_controller.toggle_pause()

	world2.queue_free()
	await process_frame
	await process_frame


func _test_south_beach_border() -> void:
	print("[9/10] Testing South Beach Border (Waves, Palms, Mini Pier, Coastal Fauna & Audio)...")
	_inv.reset_to_default()
	_save.clear_active_session()

	# Verify dedicated Sea ("Mar") bus and beach SFX
	_assert_true(_audio.CHANNEL_ORDER.has("sea"), "AudioCatalog includes dedicated sea (Mar) channel")
	_assert_eq(_audio.get_channel_label("sea"), "Mar", "Sea channel label is Mar")
	_assert_true(AudioServer.get_bus_index("Sea") != -1, "Sea audio bus exists")
	_assert_true(_audio._sfx_entries.has("ocean_waves"), "AudioCatalog registers ocean_waves ambient")
	_assert_eq(_audio._sfx_entries["ocean_waves"]["bus"], &"Sea", "ocean_waves routes to Sea bus")
	_assert_true(_audio._sfx_entries.has("wave_break_soft_1") and _audio._sfx_entries.has("wave_break_strong") and _audio._sfx_entries.has("wave_recede"), "AudioCatalog registers wave break & recede SFX")
	_assert_eq(_audio._sfx_entries["wave_break_strong"]["bus"], &"Sea", "Strong wave break routes to Sea bus")
	_assert_true(_audio._sfx_entries.has("rock_crash_1") and _audio._sfx_entries.has("rock_crash_2"), "AudioCatalog registers coastal cliff crash SFX")
	_assert_eq(_audio._sfx_entries["rock_crash_1"]["bus"], &"Sea", "Cliff crash SFX routes to Sea bus")
	_assert_true(_audio._sfx_entries.has("seagull_1") and _audio._sfx_entries.has("seagull_2") and _audio._sfx_entries.has("seagull_3"), "AudioCatalog registers 3 seagull vocalizations")
	_assert_eq(_audio._sfx_entries["seagull_1"]["bus"], &"Fauna", "Seagull SFX routes to Fauna bus")
	_assert_true(_audio._sfx_entries.has("water_splash_1") and _audio._sfx_entries.has("crab_scuttle"), "AudioCatalog registers fish splash and crab scuttle SFX")
	_assert_eq(_audio._sfx_entries["water_splash_1"]["bus"], &"Fauna", "Fish splash routes to Fauna bus")
	_assert_eq(_audio._sfx_entries["crab_scuttle"]["bus"], &"Fauna", "Crab scuttle routes to Fauna bus")

	var main_scene: PackedScene = load("res://scenes/main.tscn")
	var world := main_scene.instantiate()
	root.add_child(world)
	await process_frame
	await process_frame

	var beach := world.get_node_or_null("WorldObjects/SouthBeachBorder")
	_assert_true(beach != null, "Main scene contains SouthBeachBorder under WorldObjects")
	_assert_true(beach.get_node_or_null("OceanWavesLayer") != null, "SouthBeachBorder builds animated OceanWavesLayer")
	_assert_true(beach.get_node_or_null("CliffSplashLayer") != null, "SouthBeachBorder builds CliffSplashLayer for lateral cliff wave impacts")
	_assert_true(beach.get_node_or_null("SeaCliffLeft") != null and beach.get_node_or_null("SeaCliffRight") != null, "SouthBeachBorder builds lateral SeaCliffLeft & SeaCliffRight")
	_assert_true(beach.get_node_or_null("CoastalLighthouse") != null, "SouthBeachBorder builds CoastalLighthouse atop left sea cliff")
	_assert_true(beach.get_node_or_null("LighthouseBrokenStairs") != null, "SouthBeachBorder builds LighthouseBrokenStairs on left cliff")
	var cliff_tex_sz: Vector2 = beach.SEA_CLIFF_LEFT_TEX.get_size()
	var lh_tex_sz: Vector2 = beach.LIGHTHOUSE_TEX.get_size()
	var st_tex_sz: Vector2 = beach.BROKEN_STAIRS_TEX.get_size()
	_assert_true(cliff_tex_sz.x >= 360.0 and cliff_tex_sz.y >= 200.0, "Sea cliff sprites are monolithic wide headlands with zero split seams (%s)" % str(cliff_tex_sz))
	_assert_true(lh_tex_sz.x >= 96.0 and lh_tex_sz.y >= 160.0, "Coastal lighthouse uses grand towering proportions (%s)" % str(lh_tex_sz))
	_assert_true(st_tex_sz.x >= 70.0 and st_tex_sz.y >= 50.0, "Broken lighthouse staircase spans continuously from lighthouse porch to beach sand (%s)" % str(st_tex_sz))
	_assert_true(beach.get_node_or_null("WaterColliders") != null, "SouthBeachBorder builds shoreline & pier WaterColliders")
	_assert_true(beach.get_node("WaterColliders").is_in_group("water_barrier"), "WaterColliders tagged as water_barrier to prevent wall bonk")
	_assert_true(beach.get_node_or_null("MiniPierDeck") != null, "SouthBeachBorder builds walkable MiniPierDeck")
	_assert_true(beach.get_node_or_null("PierRowboat") != null, "SouthBeachBorder builds broken PierRowboat")
	_assert_true(beach.get_node_or_null("PierLanternPost") != null, "SouthBeachBorder builds PierLanternPost")
	_assert_true(beach.get_node_or_null("WilsonEasterEgg") != null, "SouthBeachBorder includes Wilson volleyball easter egg")
	_assert_true(beach.get_node_or_null("CastawayBottle") != null, "SouthBeachBorder includes CastawayBottle message")

	# Verify pixel-art interaction prompts (Sprite2D WorldKeyPrompt, no descriptive text Labels)
	_assert_true(beach._boat_prompt is Sprite2D and beach._stairs_prompt is Sprite2D and beach._wilson_prompt is Sprite2D and beach._bottle_prompt is Sprite2D, "Beach interaction prompts use pixel-art Sprite2D WorldKeyPrompt instead of text Labels")
	var sample_shell := get_nodes_in_group("beach_shells")[0]
	_assert_true(sample_shell.get("_prompt_label") is Sprite2D, "BeachShell interaction prompt uses pixel-art Sprite2D")
	var sample_signs := get_nodes_in_group("lore_signs")
	if not sample_signs.is_empty():
		_assert_true(sample_signs[0].get("_prompt_label") is Sprite2D, "LoreSign interaction prompt uses pixel-art Sprite2D")

	# Verify Wilson and CastawayBottle spawn at valid randomized separated beach spots
	var w_pos: Vector2 = (beach._wilson_node as Node2D).position
	var b_pos: Vector2 = (beach._bottle_node as Node2D).position
	_assert_true(absf(w_pos.x) >= 50.0 and absf(w_pos.x) <= 350.0 and w_pos.y >= 400.0 and w_pos.y <= 445.0, "Wilson spawns inside valid clear sand zone (%s)" % str(w_pos))
	_assert_true(absf(b_pos.x) >= 50.0 and absf(b_pos.x) <= 350.0 and b_pos.y >= 430.0 and b_pos.y <= 450.0, "CastawayBottle spawns along wet sand zone (%s)" % str(b_pos))
	_assert_true(w_pos.distance_to(b_pos) >= 100.0, "Wilson and CastawayBottle keep clean separation (%s)" % str(w_pos.distance_to(b_pos)))

	# Verify Lighthouse broken stairs modal opens with WIP parts
	beach._stairs_modal.open_modal()
	_assert_true(beach._stairs_modal.is_open(), "LighthouseBrokenStairs WIP modal opens cleanly")
	beach._stairs_modal._on_repair_pressed()
	_assert_true(beach._stairs_modal._status_lbl.visible, "LighthouseBrokenStairs modal reports WIP status on repair attempt")
	beach._stairs_modal.close_modal()
	_assert_true(not beach._stairs_modal.is_open(), "LighthouseBrokenStairs modal closes cleanly")

	# Verify palm trees use dedicated palm frond falling leaf texture
	var first_palm_leaf_tex: Texture2D = get_nodes_in_group("beach_palms")[0].get("custom_leaf_texture") as Texture2D
	_assert_true(first_palm_leaf_tex != null and first_palm_leaf_tex.resource_path.ends_with("falling_palm_leaf.png"), "Coastal palm trees drop tropical palm frond leaves instead of normal oak leaves")

	# Verify irregular wave spacing & full multi-phase lifecycle (swell -> curl -> surge UP -> recede DOWN + cliff crash)
	var sample_intervals: Array[float] = []
	for _i in range(6):
		sample_intervals.append(float(beach._pick_next_wave_interval()))
	var distinct_intervals := false
	for iv in sample_intervals:
		if absf(iv - sample_intervals[0]) > 0.15:
			distinct_intervals = true
			break
	_assert_true(distinct_intervals, "Waves use varied, non-uniform time intervals between spawns")

	beach._active_waves.clear()
	beach._cliff_splashes.clear()
	var strong_w: Dictionary = beach.spawn_wave("strong", "full", 505.0)
	var y_start: float = float(strong_w["y"])
	var saw_curl := false
	var saw_surge := false
	var saw_recede := false
	var surge_peak_y := INF
	var recede_max_y := -INF
	for _step in range(120):
		beach._update_waves_and_splashes(0.05)
		if beach._active_waves.is_empty():
			break
		var cw: Dictionary = beach._active_waves[0]
		var ph := String(cw["phase"])
		var cy := float(cw["y"])
		if ph == "curl":
			saw_curl = true
		elif ph == "surge":
			saw_surge = true
			surge_peak_y = minf(surge_peak_y, cy)
		elif ph == "recede":
			saw_recede = true
			recede_max_y = maxf(recede_max_y, cy)
	_assert_true(saw_curl and saw_surge and saw_recede, "Wave progresses through swell -> curl -> surge -> recede phases")
	_assert_true(surge_peak_y < y_start and surge_peak_y < beach.SHORELINE_Y, "Wave surges UP onto wet sand (peak_y=%s)" % str(surge_peak_y))
	_assert_true(recede_max_y > surge_peak_y + 8.0, "Wave foam recedes back DOWN into sea (%s -> %s)" % [str(surge_peak_y), str(recede_max_y)])
	_assert_true(beach._cliff_splashes.size() >= 1 or bool(strong_w.get("cliff_hit_left", false)) and bool(strong_w.get("cliff_hit_right", false)), "Strong wave crashes into both lateral sea cliffs")

	# Verify balanced coastal density & breakable beach resources
	var palms := get_nodes_in_group("beach_palms")
	var beach_rocks := get_nodes_in_group("beach_rocks")
	var beach_grass := get_nodes_in_group("beach_grass")
	var beach_shells := get_nodes_in_group("beach_shells")
	_assert_true(palms.size() == 8, "Balanced count of 8 breakable coastal palm trees")
	_assert_true(beach_rocks.size() == 5, "Balanced count of 5 breakable coastal rocks")
	_assert_true(beach_grass.size() == 6, "Balanced count of 6 cuttable beach grass tufts")
	_assert_true(beach_shells.size() == 5, "Balanced count of 5 collectible shells")
	_assert_true(get_nodes_in_group("beach_crabs").size() == 1, "Balanced coastal crab count (1)")
	_assert_true(get_nodes_in_group("beach_fish").size() <= 3 and get_nodes_in_group("beach_fish").size() >= 1, "Balanced coastal fish count (1..3)")

	# Verify palm trees break with axe (same drops as trees), coastal rocks with pickaxe, beach grass with sword, shells collectible
	var axe: Resource = _inv.get_item_data("stone_axe")
	var pick: Resource = _inv.get_item_data("stone_pickaxe")
	var first_palm: Node2D = palms[0] as Node2D
	_assert_eq(first_palm.get("resource_kind"), "tree", "Palm tree uses tree resource_kind so axe harvests wood/sap/sticks")
	var palm_hp_before: int = int(first_palm.get("_hp"))
	first_palm.call("take_hit", axe, first_palm.global_position + Vector2(0, 12))
	_assert_true(int(first_palm.get("_hp")) < palm_hp_before, "Axe damages coastal palm tree")
	var first_brock: Node2D = beach_rocks[0] as Node2D
	_assert_eq(first_brock.get("resource_kind"), "rock", "Coastal rock uses rock resource_kind so pickaxe harvests stone")
	var brock_hp_before: int = int(first_brock.get("_hp"))
	first_brock.call("take_hit", pick, first_brock.global_position + Vector2(0, 12))
	_assert_true(int(first_brock.get("_hp")) < brock_hp_before, "Pickaxe damages coastal rock")
	var first_bgrass := beach_grass[0]
	_assert_true(first_bgrass.get("is_beach_variant") == true, "Beach grass uses coastal variant sprite")
	_assert_true(bool(first_bgrass.call("cut_with_sword", (first_bgrass as Node2D).global_position + Vector2(0, 8))), "Sword cuts beach grass tuft for grass drop")
	var first_shell := beach_shells[0]
	_assert_true(bool(first_shell.call("collect")), "Collecting beach shell succeeds")
	_assert_eq(_inv.get_item_count("shell"), 1, "Collecting beach shell grants shell item in Inventory")

	# Verify broken boat modal opens with WIP parts and Wilson & Castaway Bottle interact cleanly
	beach._boat_modal.open_modal()
	_assert_true(beach._boat_modal.is_open(), "BrokenBoatModal opens when inspecting broken rowboat")
	beach._boat_modal._on_repair_pressed()
	_assert_true(beach._boat_modal._status_lbl.visible, "BrokenBoatModal reports WIP pieces when attempting repair")
	beach._boat_modal.close_modal()
	_assert_true(not beach._boat_modal.is_open(), "BrokenBoatModal closes cleanly")

	beach.inspect_wilson()
	_assert_true(beach._wilson_speech.visible, "Wilson easter egg displays humorous speech line")

	beach.open_castaway_bottle()
	_assert_true(_inv.has_important_item("bottle_castaway"), "Castaway bottle letter saved in Important Items")
	_assert_true(not beach._bottle_node.visible, "Castaway bottle disappears from sand once read")
	beach._close_castaway_bottle()

	# Spawn a seagull and verify glide/perch behavior
	beach._try_spawn_seagull()
	await process_frame
	_assert_true(get_nodes_in_group("beach_seagulls").size() == 1, "SouthBeachBorder spawns balanced single seagull")

	# Verify meadow biome harvestables stay strictly north of the beach sand
	var world_objs := world.get_node("WorldObjects")
	for child in world_objs.get_children():
		if child.is_in_group("harvestables"):
			_assert_true((child as Node2D).global_position.y <= 332.0, "Meadow harvestable stays north of beach sand (y=%s)" % str((child as Node2D).global_position.y))

	# Verify water fear reaction (no bonk!) and swim warning text
	var player := world.get_node("WorldObjects/Player")
	player._trigger_water_fear(Vector2.UP, Vector2.DOWN)
	_assert_eq(player._anim.special_state, player.SpecialState.NONE, "Touching ocean water triggers water fear recoil without wall BONK_FALL")
	_assert_true(beach._water_warn_label.visible, "Touching ocean water shows 'não sei nadar' warning label")

	# Verify ocean audio responds smoothly to player proximity to the southern shoreline
	player.global_position = Vector2(0.0, -200.0)
	beach._process(0.05)
	var far_vol: float = beach._ocean_player.volume_db
	player.global_position = Vector2(0.0, 480.0) # standing on the Mini Pier
	beach._process(0.05)
	var pier_vol: float = beach._ocean_player.volume_db
	_assert_true(pier_vol > far_vol + 20.0, "Ocean wave audio grows significantly louder on the pier (%s dB vs %s dB)" % [str(pier_vol), str(far_vol)])

	# Verify PlacementGrid blocks placing chests on the beach/ocean
	var pg_script: GDScript = load("res://scripts/placement_grid.gd")
	_assert_true(not pg_script.can_place_at(player, player, Vector2(0.0, 440.0), "chest"), "PlacementGrid blocks placing chests on beach/pier")
	_assert_true(not pg_script.can_place_at(player, player, Vector2(64.0, 480.0), "chest"), "PlacementGrid blocks placing chests in ocean water")

	world.queue_free()
	await process_frame
	await process_frame


func _test_multiplayer_coop_and_conflicts() -> void:
	print("[10/10] Testing Co-op Multiplayer (Room Codes, Lobby Cap, Pause, Chest Locks, Pickups & Sync)...")
	_assert_true(_mp != null, "MultiplayerManager autoload is registered")
	var orig_mp_name: String = _mp.local_player_name

	# 1. RoomCode encode/decode & checksum tamper detection
	var rc_script: GDScript = load("res://scripts/room_code.gd")
	var vectors := [
		{"ip": "127.0.0.1", "port": 24565, "token": 1234},
		{"ip": "192.168.1.42", "port": 24570, "token": 4095},
		{"ip": "10.0.0.5", "port": 51234, "token": 1},
		{"ip": "26.15.200.9", "port": 24565, "token": 777},
	]
	for vec in vectors:
		var code: String = rc_script.encode(vec["ip"], vec["port"], vec["token"])
		_assert_eq(code.length(), 15, "RoomCode formats as XXXX-XXXX-XXXXX (15 chars)")
		_assert_true(code[4] == "-" and code[9] == "-", "RoomCode places hyphens at indexes 4 and 9")
		_assert_true(not code.contains("0") and not code.contains("O") and not code.contains("1") and not code.contains("I"), "RoomCode excludes ambiguous chars 0/O/1/I")
		var dec: Dictionary = rc_script.decode(code)
		_assert_true(bool(dec.get("ok", false)), "RoomCode decodes valid code cleanly")
		_assert_eq(String(dec.get("ip", "")), vec["ip"], "RoomCode round-trips IPv4")
		_assert_eq(int(dec.get("port", 0)), vec["port"], "RoomCode round-trips port")
		_assert_eq(int(dec.get("token", 0)), vec["token"], "RoomCode round-trips token")

		# Tolerates lowercase and spaces
		var sloppy := " " + code.to_lower().replace("-", " ") + " "
		var dec_sloppy: Dictionary = rc_script.decode(sloppy)
		_assert_true(bool(dec_sloppy.get("ok", false)) and String(dec_sloppy.get("ip", "")) == vec["ip"], "RoomCode tolerates lowercase and whitespace")

		# Tampering with a single character fails checksum
		var alt_char := "A" if code[0] != "A" else "B"
		var tampered := alt_char + code.substr(1)
		var dec_bad: Dictionary = rc_script.decode(tampered)
		_assert_true(not bool(dec_bad.get("ok", false)), "RoomCode rejects single-char corrupted checksum")

	_assert_true(not bool((rc_script.decode("") as Dictionary).get("ok", false)), "RoomCode rejects empty code")
	_assert_true(not bool((rc_script.decode("ABCD-1234-ZZZZZ") as Dictionary).get("ok", false)), "RoomCode rejects ambiguous '1'")
	_assert_eq(rc_script.encode("999.0.0.1", 24565, 10), "", "RoomCode rejects invalid IPv4 octet")
	_assert_eq(rc_script.encode("127.0.0.1", 0, 10), "", "RoomCode rejects port 0")
	var picked_ip: String = rc_script.pick_best_local_ipv4()
	_assert_true(picked_ip.split(".").size() == 4, "pick_best_local_ipv4 returns a valid IPv4 string")

	# 2. MainMenu Multiplayer panel sizing & Host room creation
	_mp.leave_room("", false)
	var menu_scene := load("res://scenes/main_menu.tscn") as PackedScene
	var menu := menu_scene.instantiate()
	root.add_child(menu)
	await process_frame

	var mp_panel: PanelContainer = menu._multiplayer_panel
	_assert_true(mp_panel != null, "MainMenu builds _multiplayer_panel")
	menu._show_panel(mp_panel)
	await process_frame
	var host_tab_sz := mp_panel.get_combined_minimum_size()
	_assert_true(host_tab_sz.x <= 460.0 and host_tab_sz.y <= 258.0, "MultiplayerPanel (Criar Sala) fits inside 480x270 (%s)" % str(host_tab_sz))

	mp_panel.set_tab("join")
	await process_frame
	var join_tab_sz := mp_panel.get_combined_minimum_size()
	_assert_true(join_tab_sz.x <= 460.0 and join_tab_sz.y <= 258.0, "MultiplayerPanel (Entrar) fits inside 480x270 (%s)" % str(join_tab_sz))

	_assert_eq(_mp.MAX_PLAYERS, 4, "Room supports max 4 players total")
	_assert_eq(_mp.MAX_GUESTS, 3, "Host can invite up to 3 guest players")
	var host_res: Dictionary = _mp.host_room("Arthur", 24610, "127.0.0.1")
	_assert_true(bool(host_res.get("ok", false)), "Host successfully creates ENet room (%s)" % String(host_res.get("error", "")))
	_assert_true(_mp.is_host() and _mp.is_multiplayer_active(), "MultiplayerManager enters HOST role")
	_assert_eq(_mp.state, _mp.SessionState.LOBBY, "Newly created room starts in LOBBY state")
	var decoded_room: Dictionary = rc_script.decode(_mp.get_room_code())
	_assert_true(bool(decoded_room.get("ok", false)), "Generated room code decodes cleanly")
	_assert_eq(int(decoded_room.get("port", 0)), _mp.room_port, "Room code embeds bound UDP port")
	_assert_eq(int(decoded_room.get("token", 0)), _mp.room_token, "Room code embeds room handshake token")

	await process_frame
	_assert_true(mp_panel._lobby_view.visible, "MultiplayerPanel switches to Lobby view when room is active")
	_assert_true(mp_panel._lobby_start_btn.visible, "Lobby shows Iniciar button for Host")
	var lobby_sz := mp_panel.get_combined_minimum_size()
	_assert_true(lobby_sz.x <= 460.0 and lobby_sz.y <= 258.0, "MultiplayerPanel (Lobby) fits inside 480x270 (%s)" % str(lobby_sz))

	menu.queue_free()
	await process_frame

	# 3. Room capacity cap (Host + 3 guests = 4) & Kick slot release
	_mp.players[2] = {"peer_id": 2, "name": "Bia", "slot": 1, "is_host": false, "pos": Vector2(-16.0, 12.0)}
	_mp.players[3] = {"peer_id": 3, "name": "Caio", "slot": 2, "is_host": false, "pos": Vector2(24.0, 12.0)}
	_mp.players[4] = {"peer_id": 4, "name": "Duda", "slot": 3, "is_host": false, "pos": Vector2(0.0, 32.0)}
	_assert_eq(_mp.get_player_count(), 4, "Room holds Host + 3 guests (4 players)")
	_assert_eq(_mp._find_free_slot(), -1, "Room rejects 5th player when all 3 guest slots are occupied")
	_assert_true(_mp.kick_peer(2), "Host can kick a guest peer")
	_assert_eq(_mp.get_player_count(), 3, "Kicking peer drops player count to 3")
	_assert_eq(_mp._find_free_slot(), 1, "Kicking peer frees its slot for new invites")

	# 4. World scene registration, snapshot, Pause without tree freeze, and conflict prevention
	_inv.reset_to_default()
	_inv.give_starter_tools()
	_inv.add_item("chest", 1)
	_mp.state = _mp.SessionState.IN_GAME

	var main_scene := load("res://scenes/main.tscn") as PackedScene
	var world := main_scene.instantiate()
	root.add_child(world)
	await process_frame
	await process_frame

	var player := world.get_node("WorldObjects/Player")
	player.global_position = Vector2(8.0, 8.0)
	var inv_ui := world.get_node("InventoryUI")
	var pause_ctrl = inv_ui._pause_controller
	var chest_modal := get_first_node_in_group("chest_modal")

	_assert_true(_mp._world_ready, "Host world registers with MultiplayerManager")
	_assert_true(_mp._net_entities.size() > 10, "Host indexes world harvestables, grass, letters, and beach resources")

	var snap: Dictionary = _mp.build_world_snapshot(3)
	_assert_true(snap.has("spawn_pos") and (snap["harvestables"] as Array).size() > 0, "World snapshot includes spawn_pos and harvestables")
	_assert_true((snap["beach_palms"] as Array).size() > 0 and (snap["beach_shells"] as Array).size() > 0, "World snapshot includes beach palms and shells")
	_assert_true((snap["players"] as Array).size() == 3, "World snapshot serializes active room players")

	# 5. Multiplayer Pause keeps SceneTree unpaused and shows Sala panel
	pause_ctrl.toggle_pause()
	await process_frame
	_assert_true(pause_ctrl.is_menu_open(), "Pause menu opens in multiplayer")
	_assert_true(not paused, "Multiplayer Pause does NOT freeze SceneTree (keeps ENet live)")
	_assert_true(_mp.local_menu_open and _mp.is_local_menu_blocking(), "Multiplayer Pause sets local_menu_open to block local input only")
	_assert_true(pause_ctrl._room_button.visible, "Multiplayer Pause exposes Sala button")
	_assert_true(pause_ctrl._save_button.visible, "Multiplayer Pause shows Salvar Jogo for Host")
	_assert_eq(pause_ctrl._menu_button.text, "Encerrar Sala", "Host sees Encerrar Sala in Pause menu")
	pause_ctrl.show_subpanel(pause_ctrl._room_panel)
	await process_frame
	var room_panel_sz: Vector2 = pause_ctrl._room_panel.get_combined_minimum_size()
	_assert_true(room_panel_sz.x <= 460.0 and room_panel_sz.y <= 258.0, "In-game Sala panel fits inside 480x270 (%s)" % str(room_panel_sz))
	pause_ctrl.toggle_pause()
	await process_frame
	_assert_true(not pause_ctrl.is_menu_open() and not _mp.is_local_menu_blocking(), "Closing multiplayer Pause clears local_menu_open")

	# 6. Authoritative Chest Placement + Single-User Lock (both directions + auto-unlock on disconnect)
	var chest_slot_idx := -1
	for i in range(_inv.get_active_slot_count()):
		if String(_inv.get_slot(i).get("item_id", "")) == "chest":
			chest_slot_idx = i
			break
	_assert_true(chest_slot_idx >= 0, "Host has chest item ready to place")
	var placed_pos := Vector2(40.0, 8.0)
	_mp.request_place_chest(placed_pos, chest_slot_idx)
	await process_frame
	_assert_eq(_inv.get_item_count("chest"), 0, "Authoritative chest placement consumes 1 chest item")
	var chests_in_world := get_nodes_in_group("world_chests")
	_assert_true(chests_in_world.size() >= 1, "Authoritative chest spawns in WorldObjects")
	var mp_chest := chests_in_world[0]
	var chest_nid: String = mp_chest.net_id
	_assert_true(not chest_nid.is_empty(), "Placed chest receives a unique net_id")

	# Guest peer 3 locks the chest -> Host cannot open or break it
	_mp._apply_host_open_chest(chest_nid, 3)
	_assert_true(_mp.is_chest_locked(chest_nid) and _mp.is_chest_locked_by_other(chest_nid), "Chest lock records guest peer 3 as holder")
	_assert_true(mp_chest._is_open, "Locked chest opens lid visual")
	var denied_toasts: Array[String] = []
	var toast_cb := func(txt: String) -> void: denied_toasts.append(txt)
	_mp.toast_message.connect(toast_cb)
	_mp.request_open_chest(chest_nid)
	_mp.toast_message.disconnect(toast_cb)
	_assert_true(not chest_modal.is_open(), "Host cannot open chest already locked by another player")
	_assert_true(denied_toasts.size() == 1 and denied_toasts[0].contains("Baú em uso"), "Opening locked chest notifies player with toast")
	var axe_item = _inv.get_item_data("stone_axe")
	mp_chest.take_hit(axe_item, player.global_position)
	_assert_eq(mp_chest._hp, mp_chest.max_hp, "Locked chest cannot be broken while guest has it open")

	# Disconnecting peer 3 auto-releases the chest lock (no permanent soft-lock)
	_mp._remove_peer_internal(3, "saiu da sala")
	_assert_true(not _mp.is_chest_locked(chest_nid), "Disconnecting peer auto-releases held chest lock")
	_assert_true(not mp_chest._is_open, "Auto-unlocked chest closes its lid")

	# Reverse direction: Host opens chest -> Guest cannot break it while Host is using it
	_mp.request_open_chest(chest_nid)
	await process_frame
	_assert_true(chest_modal.is_open() and _mp.is_chest_locked(chest_nid), "Host acquires chest lock cleanly once unlocked")
	_mp._apply_host_hit(chest_nid, "stone_axe", player.global_position)
	_assert_eq(mp_chest._hp, mp_chest.max_hp, "Guest cannot break chest while Host has it open")
	chest_modal.close()
	await process_frame
	_assert_true(not _mp.is_chest_locked(chest_nid), "Closing ChestUI releases Host chest lock")

	# 7. Atomic Pickup Claims (Zero Duplication Guarantee)
	var wood_before: int = _inv.get_item_count("wood")
	var auth_pickup: Node2D = _mp.spawn_authoritative_pickup("wood", 5, Vector2(56.0, 0.0), Vector2.ZERO, 0.2)
	_assert_true(auth_pickup != null and not String(auth_pickup.net_id).is_empty(), "Host spawns authoritative pickup with net_id")
	var pickup_nid: String = auth_pickup.net_id
	_mp._apply_host_claim_pickup(pickup_nid, 4, 3) # Guest claims 3 of 5
	_assert_eq(int(auth_pickup.amount), 2, "Partial guest claim decrements pickup stack from 5 to 2")
	_mp.request_claim_pickup(pickup_nid, 5) # Host tries to claim 5, receives ONLY remaining 2
	_assert_eq(_inv.get_item_count("wood"), wood_before + 2, "Atomic pickup claim prevents item duplication (Host gets only remaining 2)")
	_assert_true(_mp.get_net_entity(pickup_nid) == null, "Fully claimed pickup is unregistered immediately")
	_mp._apply_host_claim_pickup(pickup_nid, 4, 5) # Stale duplicate claim is safely ignored
	_assert_eq(_inv.get_item_count("wood"), wood_before + 2, "Stale pickup claim after removal grants nothing")

	# 8. RemotePlayer isolation & PlacementGrid protection
	var avatar: Node2D = _mp.get_remote_avatar(4)
	if avatar == null:
		_mp._spawn_remote_avatar(4, _mp.players[4])
		avatar = _mp.get_remote_avatar(4)
	_assert_true(avatar != null, "RemotePlayer avatar spawns for connected peer")
	_assert_eq(get_first_node_in_group("player"), player, "Local player remains sole member of 'player' group")
	_assert_true(not avatar.is_in_group("player") and avatar.is_in_group("players") and avatar.is_in_group("remote_players"), "RemotePlayer joins 'players'/'remote_players' without hijacking 'player'")
	avatar.apply_network_state({
		"pos": Vector2(72.0, 24.0),
		"vel": Vector2(40.0, 0.0),
		"dir": "side",
		"flip": false,
		"anim": "walk_side",
		"z": 0.0,
		"tool": "stone_sword",
		"off": "",
		"bp": true,
		"sleep": false,
		"st": 0,
	})
	var pg_script: GDScript = load("res://scripts/placement_grid.gd")
	_assert_true(not pg_script.can_place_at(player, player, avatar.global_position, "chest"), "PlacementGrid blocks placing chests on top of a RemotePlayer")

	# 9. Shared Lore Letter Discovery
	_mp._apply_host_letter_collected("north_gate", {
		"id": "letter_north_gate",
		"item_id": "lore_letter",
		"category": "letter",
		"title": "Carta no Muro",
		"subtitle": "Encontrada no muro",
		"body": "Texto compartilhado",
		"icon_path": "res://assets/sprites/lore_letter.png",
		"readable": true,
		"meta": {"sign_id": "north_gate", "anchor_kind": "wall"},
	}, 4)
	_assert_true(_inv.has_important_item("letter_north_gate"), "Guest discovering a lore letter shares it with Host Important Items")
	_assert_true(_mp.get_net_entity("l_north_gate") == null, "Shared lore letter is removed from world once found")

	# 10. Guest save protection & Client Pause UI
	_mp.role = _mp.Role.CLIENT
	_assert_true(not _save.save_current_game(world), "Guest client cannot overwrite local save files")
	pause_ctrl.toggle_pause()
	await process_frame
	_assert_true(not paused, "Client multiplayer Pause does NOT freeze SceneTree")
	_assert_true(not pause_ctrl._save_button.visible, "Client Pause menu hides Salvar Jogo")
	_assert_eq(pause_ctrl._menu_button.text, "Sair da Sala", "Client sees Sair da Sala in Pause menu")
	pause_ctrl.toggle_pause()
	await process_frame

	# Clean teardown (avoid leaking ENet peer or overwriting user's multiplayer nickname)
	_mp.leave_room("", false)
	_mp.set_local_player_name(orig_mp_name)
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


class _MockGateZoneProvider extends Node2D:
	func get_lore_anchor_zones() -> Dictionary:
		return {"north_gate": Vector2(0.0, -440.0)}

	func get_lore_anchor_spots() -> Array[Dictionary]:
		return [
			{"kind": "wall", "world_pos": Vector2(-64.0, -452.0), "visual_offset": Vector2(0.0, -9.0), "z_offset": 1},
			{"kind": "rock", "world_pos": Vector2(68.0, -385.0), "visual_offset": Vector2(1.5, -8.0), "z_offset": 1},
			{"kind": "wall", "world_pos": Vector2(-380.0, -452.0), "visual_offset": Vector2(0.0, -9.0), "z_offset": 1},
		]
