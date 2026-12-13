class_name PlayerStamina
extends RefCounted
## Manages player stamina consumption, regeneration, exhaustion state, and tired thresholds.

var current: float = 100.0
var max_stamina: float = 100.0
var is_exhausted: bool = false
var regen_delay_timer: float = 0.0


func setup(p_max: float) -> void:
	max_stamina = maxf(1.0, p_max)
	current = max_stamina
	is_exhausted = false
	regen_delay_timer = 0.0


func consume(amount: float, regen_delay: float) -> bool:
	var prev_stamina := current
	var prev_exhausted := is_exhausted
	current = maxf(0.0, current - amount)
	regen_delay_timer = regen_delay
	if current <= 0.0:
		is_exhausted = true
	return not is_equal_approx(prev_stamina, current) or prev_exhausted != is_exhausted


func update(delta: float, draining: bool, fast_regen: bool, sitting_regen: bool, cfg: Dictionary) -> bool:
	var prev_stamina := current
	var prev_exhausted := is_exhausted
	if draining:
		current = maxf(0.0, current - float(cfg["drain_rate"]) * delta)
		regen_delay_timer = float(cfg["regen_delay"])
		if current <= 0.0:
			is_exhausted = true
	elif regen_delay_timer > 0.0:
		regen_delay_timer = maxf(0.0, regen_delay_timer - delta)
	elif current < max_stamina:
		var rate := float(cfg["regen_sit"]) if sitting_regen else (float(cfg["regen_idle"]) if fast_regen else float(cfg["regen_move"]))
		current = minf(max_stamina, current + rate * delta)
		if is_exhausted and current >= float(cfg["exhausted_threshold"]):
			is_exhausted = false
	return not is_equal_approx(prev_stamina, current) or prev_exhausted != is_exhausted


func can_jump() -> bool:
	return not is_exhausted and current >= 4.0


func is_tired(is_sitting: bool, is_running: bool) -> bool:
	return is_exhausted or (not is_sitting and not is_running and current < max_stamina * 0.25)
