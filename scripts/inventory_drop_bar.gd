class_name InventoryDropBar
extends HBoxContainer
## Compact item drop bar with a quantity slider, count readout, and "Dropar" button.

signal drop_requested(quantity: int)

var slider: HSlider
var qty_label: Label
var drop_btn: Button


func setup() -> void:
	add_theme_constant_override("separation", 5)
	visible = false

	slider = HSlider.new()
	slider.min_value = 1
	slider.max_value = 1
	slider.step = 1
	slider.value = 1
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.value_changed.connect(func(v: float) -> void:
		if qty_label:
			qty_label.text = str(int(round(v)))
	)
	add_child(slider)

	qty_label = Label.new()
	qty_label.text = "1"
	qty_label.custom_minimum_size = Vector2(18, 0)
	qty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	qty_label.add_theme_font_size_override("font_size", 8)
	qty_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.72, 1.0))
	add_child(qty_label)

	drop_btn = SettingsPanels.make_button("Dropar", func() -> void:
		drop_requested.emit(get_selected_qty())
	, 50.0, 16.0, 7)
	drop_btn.focus_mode = Control.FOCUS_NONE
	add_child(drop_btn)


func get_selected_qty() -> int:
	return int(round(slider.value)) if slider else 1


func sync_for_slot(slot: Dictionary) -> void:
	if slider == null or qty_label == null:
		return
	if slot.is_empty():
		visible = false
		return
	var count := maxi(1, int(slot.get("count", 1)))
	visible = true
	slider.min_value = 1
	slider.max_value = count
	slider.editable = count > 1
	var clamped_val := clampi(int(round(slider.value)), 1, count)
	slider.set_value_no_signal(clamped_val)
	qty_label.text = str(clamped_val)
