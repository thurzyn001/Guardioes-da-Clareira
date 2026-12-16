class_name AudioSettingsStore
extends RefCounted
## Persists and restores per-channel audio volumes, mutes, and music playback mode.

const SETTINGS_PATH := "user://audio_settings.cfg"
const Catalog := preload("res://scripts/audio_catalog.gd")


static func save_settings(channel_state: Dictionary, music_mode: int) -> void:
	var cfg := ConfigFile.new()
	for ch_id in Catalog.CHANNEL_ORDER:
		var st: Dictionary = channel_state.get(ch_id, {})
		var vol := float(st.get("volume", 1.0))
		cfg.set_value("audio", ch_id + "_volume", vol)
		cfg.set_value("audio", ch_id + "_muted", bool(st.get("muted", false)))
		cfg.set_value("audio", ch_id + "_prev_volume", float(st.get("prev_volume", vol)))
	cfg.set_value("audio", "music_mode", music_mode)
	cfg.save(SETTINGS_PATH)


static func load_settings(channel_state: Dictionary, default_mode: int) -> int:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return default_mode
	for ch_id in Catalog.CHANNEL_ORDER:
		if not channel_state.has(ch_id):
			continue
		var key_prefix := str(ch_id)
		if ch_id == "fauna" and not cfg.has_section_key("audio", "fauna_volume") and cfg.has_section_key("audio", "birds_volume"):
			key_prefix = "birds"
		var def_vol := float(Catalog.CHANNELS[ch_id]["default_vol"])
		var vol := clampf(float(cfg.get_value("audio", key_prefix + "_volume", def_vol)), 0.0, 1.0)
		channel_state[ch_id]["volume"] = vol
		channel_state[ch_id]["muted"] = bool(cfg.get_value("audio", key_prefix + "_muted", false))
		channel_state[ch_id]["prev_volume"] = clampf(float(cfg.get_value("audio", key_prefix + "_prev_volume", vol)), 0.0, 1.0)
	var saved_mode := int(cfg.get_value("audio", "music_mode", default_mode))
	return clampi(saved_mode, 0, 2)
