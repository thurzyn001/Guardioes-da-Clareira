class_name InventoryCraftingTab
extends VBoxContainer
## Scrollable Crafting list tab showing required ingredients, WIP badges, and craft feedback.

const Catalog := preload("res://scripts/crafting_catalog.gd")
const MIN_SCROLL_HEIGHT := 34.0
const MAX_SCROLL_HEIGHT := 156.0
const MAX_SCROLL_HEIGHT_WITH_STATUS := 134.0

signal layout_changed

var _content_width: float = 330.0
var _scroll: ScrollContainer
var _list_box: VBoxContainer
var _status_panel: PanelContainer
var _status_lbl: Label
var _last_status_text: String = ""
var _last_status_color: Color = Color(0.88, 0.82, 0.72, 0.95)


func setup(content_width: float) -> void:
	_content_width = content_width
	add_theme_constant_override("separation", 4)
	_build_ui()
	refresh()


func get_last_status_text() -> String:
	return _last_status_text


func _build_ui() -> void:
	_scroll = ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(_content_width, MIN_SCROLL_HEIGHT)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	add_child(_scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 4)
	_scroll.add_child(_list_box)

	_status_panel = PanelContainer.new()
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = Color(0.12, 0.08, 0.12, 0.78)
	ssb.border_color = Color(0.49, 0.37, 0.39, 0.90)
	ssb.set_border_width_all(1)
	ssb.set_corner_radius_all(3)
	ssb.set_content_margin_all(4)
	_status_panel.add_theme_stylebox_override("panel", ssb)
	_status_panel.visible = false
	add_child(_status_panel)

	_status_lbl = Label.new()
	_status_lbl.text = _last_status_text
	_status_lbl.custom_minimum_size = Vector2(_content_width - 14.0, 0)
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.add_theme_font_size_override("font_size", 7)
	_status_lbl.add_theme_color_override("font_color", _last_status_color)
	_status_panel.add_child(_status_lbl)


func refresh() -> void:
	if _list_box == null:
		return
	for child in _list_box.get_children():
		_list_box.remove_child(child)
		child.queue_free()

	for recipe in Catalog.RECIPES:
		_list_box.add_child(_build_recipe_card(recipe))

	if _status_panel and _status_lbl:
		_status_panel.visible = not _last_status_text.is_empty()
		_status_lbl.text = _last_status_text
		_status_lbl.add_theme_color_override("font_color", _last_status_color)

	_sync_scroll_height()
	call_deferred("_sync_scroll_height")


func _sync_scroll_height() -> void:
	if _scroll == null or _list_box == null:
		return
	var max_h := MAX_SCROLL_HEIGHT_WITH_STATUS if (_status_panel and _status_panel.visible) else MAX_SCROLL_HEIGHT
	var natural_h := _list_box.get_combined_minimum_size().y
	var desired_h := MIN_SCROLL_HEIGHT if Catalog.RECIPES.is_empty() else clampf(natural_h + 4.0, MIN_SCROLL_HEIGHT, max_h)
	_scroll.custom_minimum_size = Vector2(_content_width, desired_h)
	layout_changed.emit()


func attempt_craft(recipe_id: String) -> Dictionary:
	var res := Catalog.try_craft(recipe_id)
	_last_status_text = String(res.get("message", ""))
	if bool(res.get("ok", false)):
		_last_status_color = Color(0.62, 0.94, 0.60, 1.0)
		AudioManager.play_sfx("pickup", 0.06, -2.0)
	elif bool(res.get("wip", false)):
		_last_status_color = Color(1.0, 0.68, 0.34, 1.0)
		AudioManager.play_sfx("clink_immune", 0.06, -4.0)
	else:
		_last_status_color = Color(1.0, 0.56, 0.52, 1.0)
		AudioManager.play_sfx("clink_immune", 0.08, -6.0)
	refresh()
	return res


func _build_recipe_card(recipe: Dictionary) -> PanelContainer:
	var recipe_id := String(recipe.get("id", ""))
	var is_wip := bool(recipe.get("wip", false))
	var has_mats := Catalog.has_all_ingredients(recipe)
	var out_data := Inventory.get_item_data(String(recipe.get("output_id", "")))

	var card := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.22, 0.16, 0.13, 0.84) if is_wip else Color(0.21, 0.15, 0.19, 0.84)
	sb.border_color = Color(0.92, 0.64, 0.28, 0.95) if is_wip else (Color(0.58, 0.82, 0.54, 0.92) if has_mats else Color(0.52, 0.40, 0.42, 0.90))
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(5)
	card.add_theme_stylebox_override("panel", sb)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	card.add_child(row)

	var icon_box := PanelContainer.new()
	var isb := StyleBoxFlat.new()
	isb.bg_color = Color(0.14, 0.10, 0.13, 0.92)
	isb.border_color = Color(0.52, 0.40, 0.42, 0.95)
	isb.set_border_width_all(1)
	isb.set_corner_radius_all(3)
	isb.set_content_margin_all(3)
	icon_box.add_theme_stylebox_override("panel", isb)
	icon_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(icon_box)

	var icon_rect := TextureRect.new()
	icon_rect.texture = out_data.icon if out_data else null
	icon_rect.custom_minimum_size = Vector2(18, 18)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_box.add_child(icon_rect)

	var info_col := VBoxContainer.new()
	info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_col.add_theme_constant_override("separation", 2)
	row.add_child(info_col)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 5)
	info_col.add_child(title_row)

	var title_lbl := Label.new()
	var out_amt := int(recipe.get("output_amount", 1))
	title_lbl.text = "%s%s" % [String(recipe.get("name", recipe_id)), (" ×%d" % out_amt) if out_amt > 1 else ""]
	title_lbl.add_theme_font_size_override("font_size", 8)
	title_lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.66, 1.0))
	title_row.add_child(title_lbl)

	if is_wip:
		var wip_pill := PanelContainer.new()
		var wsb := StyleBoxFlat.new()
		wsb.bg_color = Color(0.88, 0.54, 0.14, 0.96)
		wsb.border_color = Color(1.0, 0.86, 0.44, 1.0)
		wsb.set_border_width_all(1)
		wsb.set_corner_radius_all(3)
		wsb.set_content_margin_all(2)
		wip_pill.add_theme_stylebox_override("panel", wsb)
		title_row.add_child(wip_pill)

		var wip_lbl := Label.new()
		wip_lbl.text = "⚠ WIP"
		wip_lbl.add_theme_font_size_override("font_size", 6)
		wip_lbl.add_theme_color_override("font_color", Color(0.14, 0.08, 0.06, 1.0))
		wip_pill.add_child(wip_lbl)

	var desc_lbl := Label.new()
	desc_lbl.text = String(recipe.get("description", ""))
	desc_lbl.custom_minimum_size = Vector2(maxf(120.0, _content_width - 122.0), 0)
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_font_size_override("font_size", 6)
	desc_lbl.add_theme_color_override("font_color", Color(0.86, 0.82, 0.78, 0.92))
	info_col.add_child(desc_lbl)

	var ing_row := HBoxContainer.new()
	ing_row.add_theme_constant_override("separation", 6)
	info_col.add_child(ing_row)

	for ing in recipe.get("ingredients", []):
		var ing_id := String(ing.get("item_id", ""))
		var need := int(ing.get("amount", 1))
		var have := Inventory.get_item_count(ing_id)
		var ing_data := Inventory.get_item_data(ing_id)
		var ing_name := ing_data.display_name if ing_data else ing_id

		var ing_lbl := Label.new()
		ing_lbl.text = "%s: %d/%d" % [ing_name, have, need]
		ing_lbl.add_theme_font_size_override("font_size", 6)
		ing_lbl.add_theme_color_override(
			"font_color",
			Color(0.62, 0.94, 0.60, 1.0) if have >= need else Color(1.0, 0.68, 0.60, 1.0)
		)
		ing_row.add_child(ing_lbl)

	var action_text := "⚠ WIP" if is_wip else "Construir"
	var action_btn := SettingsPanels.make_button(action_text, func() -> void:
		attempt_craft(recipe_id)
	, 58.0, 18.0, 7)
	action_btn.focus_mode = Control.FOCUS_NONE
	action_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(action_btn)

	return card
