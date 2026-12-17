extends Node
## Autoload managing multi-variant SFX pool, 6 independent audio buses, ambient wind/fauna, and 10 music tracks.

signal settings_changed
signal track_started(track_index: int, track_title: String)
signal music_pause_toggled(is_paused: bool)

enum MusicMode { ORDER, SHUFFLE, SELECT }

const Catalog := preload("res://scripts/audio_catalog.gd")
const SettingsStore := preload("res://scripts/audio_settings_store.gd")
const GrassTuftScript := preload("res://scripts/grass_tuft.gd")
const BackVisualsScript := preload("res://scripts/player_back_visuals.gd")

const SFX_POOL_SIZE := 16
const SFX_THROTTLE_MS := 65
const CHANNEL_ORDER := Catalog.CHANNEL_ORDER
const CHANNELS := Catalog.CHANNELS

var music_mode: MusicMode = MusicMode.ORDER
var _channel_state: Dictionary = {}

var _sfx_entries: Dictionary = {}
var _sfx_pool: Array[AudioStreamPlayer] = []
var _sfx_pool_idx: int = 0
var _last_group_choice: Dictionary = {}
var _last_sfx_time_ms: Dictionary = {}

var _music_streams: Array[AudioStream] = []
var _music_player: AudioStreamPlayer
var _ambient_player: AudioStreamPlayer
var _bird_timer: Timer
var _music_queue: Array[int] = []
var _history: Array[int] = []
var _current_track_idx: int = -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_init_channels()
	_ensure_buses()
	_load_streams()
	_create_players()
	music_mode = SettingsStore.load_settings(_channel_state, int(MusicMode.ORDER)) as MusicMode
	_apply_all_buses()
	_start_ambient()
	_play_next_track()


func is_audio_output_active() -> bool:
	return DisplayServer.get_name() != "headless" and AudioServer.get_driver_name() != "Dummy"


func _exit_tree() -> void:
	if _bird_timer:
		_bird_timer.stop()
	if _ambient_player:
		_ambient_player.stop()
		_ambient_player.stream = null
	if _music_player:
		if _music_player.finished.is_connected(_play_next_track):
			_music_player.finished.disconnect(_play_next_track)
		_music_player.stop()
		_music_player.stream = null
	for p in _sfx_pool:
		p.stop()
		p.stream = null
	_music_streams.clear()
	_sfx_entries.clear()
	GrassTuftScript.clear_shared_caches()
	BackVisualsScript.clear_shared_caches()


func _init_channels() -> void:
	for ch_id in CHANNELS:
		_channel_state[ch_id] = {
			"volume": float(CHANNELS[ch_id]["default_vol"]),
			"prev_volume": float(CHANNELS[ch_id]["default_vol"]),
			"muted": false,
		}


func _ensure_buses() -> void:
	for ch_id in CHANNEL_ORDER:
		var bus_name: String = CHANNELS[ch_id]["bus"]
		var send_name: String = CHANNELS[ch_id].get("send", "Master")
		if AudioServer.get_bus_index(bus_name) == -1:
			var idx := AudioServer.bus_count
			AudioServer.add_bus(idx)
			AudioServer.set_bus_name(idx, bus_name)
		# Nature buses (fauna/wind/grass/leaves) feed into SFX, so the
		# "Efeitos (geral)" slider controls every effect at once while
		# each nature slider stays as a relative trim.
		AudioServer.set_bus_send(AudioServer.get_bus_index(bus_name), StringName(send_name))


func _load_streams() -> void:
	for key in Catalog.SFX_DEFS:
		var def: Dictionary = Catalog.SFX_DEFS[key]
		var stream := load(def["path"]) as AudioStream
		if stream:
			_sfx_entries[key] = {"stream": stream, "bus": StringName(def["bus"])}

	for info in Catalog.TRACK_INFOS:
		var stream := load(info["path"]) as AudioStream
		if stream:
			_music_streams.append(stream)


func _create_players() -> void:
	for _i in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX"
		add_child(p)
		_sfx_pool.append(p)

	_music_player = AudioStreamPlayer.new()
	_music_player.bus = &"Music"
	_music_player.finished.connect(_play_next_track)
	add_child(_music_player)

	_ambient_player = AudioStreamPlayer.new()
	_ambient_player.bus = &"Wind"
	_ambient_player.volume_db = -10.0
	add_child(_ambient_player)

	_bird_timer = Timer.new()
	_bird_timer.one_shot = true
	_bird_timer.timeout.connect(_on_bird_timer_timeout)
	add_child(_bird_timer)


func _start_ambient() -> void:
	var wind := load(Catalog.AMBIENT_WIND_PATH) as AudioStream
	if wind is AudioStreamWAV:
		var wav := wind.duplicate() as AudioStreamWAV
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(roundf(wav.get_length() * float(wav.mix_rate)))
		_ambient_player.stream = wav
		if is_audio_output_active():
			_ambient_player.play()
	elif wind:
		_ambient_player.stream = wind
		if is_audio_output_active():
			_ambient_player.play()

	_schedule_next_bird()


func _schedule_next_bird() -> void:
	if _bird_timer:
		_bird_timer.start(randf_range(10.0, 18.0))


func _on_bird_timer_timeout() -> void:
	if not get_tree().paused:
		play_sfx("bird", 0.14, -10.0)
	_schedule_next_bird()


func play_sfx(sfx_id: String, pitch_jitter: float = 0.06, volume_db: float = 0.0, bus_override: StringName = &"") -> void:
	var throttle_key := sfx_id if bus_override == &"" else "%s:%s" % [String(bus_override), sfx_id]
	var now_ms := Time.get_ticks_msec()
	if now_ms - int(_last_sfx_time_ms.get(throttle_key, -999)) < SFX_THROTTLE_MS:
		return

	var resolved_id := sfx_id
	if Catalog.SFX_GROUPS.has(sfx_id):
		var variants: Array = Catalog.SFX_GROUPS[sfx_id]
		var prev_choice: String = _last_group_choice.get(sfx_id, "")
		var candidate: String = variants[randi() % variants.size()]
		if variants.size() > 1 and candidate == prev_choice:
			candidate = variants[(variants.find(candidate) + randi_range(1, variants.size() - 1)) % variants.size()]
		_last_group_choice[sfx_id] = candidate
		resolved_id = candidate

	var entry: Dictionary = _sfx_entries.get(resolved_id, {})
	if entry.is_empty() or _sfx_pool.is_empty():
		return

	var chosen: AudioStreamPlayer = null
	for p in _sfx_pool:
		if not p.playing:
			chosen = p
			break
	if chosen == null:
		chosen = _sfx_pool[_sfx_pool_idx]
		_sfx_pool_idx = (_sfx_pool_idx + 1) % _sfx_pool.size()

	_last_sfx_time_ms[throttle_key] = now_ms
	chosen.bus = bus_override if bus_override != &"" else entry["bus"]
	chosen.stream = entry["stream"]
	chosen.volume_db = volume_db
	chosen.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter) if pitch_jitter > 0.0 else 1.0
	if is_audio_output_active():
		chosen.play()


func get_channel_label(channel_id: String) -> String:
	return String(CHANNELS.get(channel_id, {}).get("label", channel_id))


func get_channel_volume(channel_id: String) -> float:
	return float(_channel_state.get(channel_id, {}).get("volume", 1.0))


## Volume as shown in the UI: 0 while muted, even though the stored
## volume is kept so unmuting restores the previous level.
func get_channel_display_volume(channel_id: String) -> float:
	return 0.0 if is_channel_muted(channel_id) else get_channel_volume(channel_id)


func is_channel_muted(channel_id: String) -> bool:
	return bool(_channel_state.get(channel_id, {}).get("muted", false))


func set_channel_volume(channel_id: String, vol: float) -> void:
	if not _channel_state.has(channel_id):
		return
	_channel_state[channel_id]["volume"] = clampf(vol, 0.0, 1.0)
	if vol > 0.001:
		_channel_state[channel_id]["prev_volume"] = clampf(vol, 0.0, 1.0)
		# Dragging the slider up from the muted 0% position unmutes.
		_channel_state[channel_id]["muted"] = false
	_apply_channel_bus(channel_id)
	SettingsStore.save_settings(_channel_state, int(music_mode))
	settings_changed.emit()


func set_channel_muted(channel_id: String, muted: bool) -> void:
	if not _channel_state.has(channel_id):
		return
	if muted:
		var current := get_channel_volume(channel_id)
		if current > 0.001:
			_channel_state[channel_id]["prev_volume"] = current
	elif get_channel_volume(channel_id) <= 0.001:
		# Unmuting from a slider left at 0 restores the last audible level.
		var prev := float(_channel_state[channel_id].get("prev_volume", 0.0))
		_channel_state[channel_id]["volume"] = prev if prev > 0.001 else float(CHANNELS[channel_id]["default_vol"])
	_channel_state[channel_id]["muted"] = muted
	_apply_channel_bus(channel_id)
	SettingsStore.save_settings(_channel_state, int(music_mode))
	settings_changed.emit()


func toggle_channel_muted(channel_id: String) -> void:
	set_channel_muted(channel_id, not is_channel_muted(channel_id))


func cycle_music_mode() -> void:
	var next_mode := (int(music_mode) + 1) % 3
	set_music_mode(next_mode as MusicMode)


func set_music_mode(mode: MusicMode) -> void:
	music_mode = mode
	_music_queue.clear()
	SettingsStore.save_settings(_channel_state, int(music_mode))
	settings_changed.emit()


func get_music_mode_label() -> String:
	match music_mode:
		MusicMode.ORDER:
			return "Ordem Padrão"
		MusicMode.SHUFFLE:
			return "Aleatório"
		MusicMode.SELECT:
			return "Selecione"
	return "Ordem Padrão"


func get_track_count() -> int:
	return _music_streams.size()


func get_current_track_index() -> int:
	return _current_track_idx


func get_track_title(index: int) -> String:
	if index < 0 or index >= Catalog.TRACK_INFOS.size():
		return "-"
	return String(Catalog.TRACK_INFOS[index]["title"])


func get_current_track_name() -> String:
	return get_track_title(_current_track_idx)


func is_music_paused() -> bool:
	return _music_player != null and _music_player.stream_paused


func toggle_music_pause() -> void:
	if _music_player == null:
		return
	_music_player.stream_paused = not _music_player.stream_paused
	settings_changed.emit()
	music_pause_toggled.emit(_music_player.stream_paused)


func get_music_position() -> float:
	if _music_player == null or _music_player.stream == null:
		return 0.0
	return _music_player.get_playback_position()


func get_music_length() -> float:
	if _music_player == null or _music_player.stream == null:
		return 0.0
	return _music_player.stream.get_length()


func seek_music(delta_seconds: float) -> void:
	if _music_player == null or _music_player.stream == null:
		return
	var length := _music_player.stream.get_length()
	var target := _music_player.get_playback_position() + delta_seconds
	if target >= length - 0.15:
		skip_music_track()
		return
	target = maxf(0.0, target)
	var was_paused := _music_player.stream_paused
	_music_player.seek(target)
	_music_player.stream_paused = was_paused
	settings_changed.emit()


func play_track(index: int, record_history: bool = true, emit_toast: bool = true) -> void:
	if _music_streams.is_empty():
		return
	var clamped := clampi(index, 0, _music_streams.size() - 1)
	if record_history and _current_track_idx >= 0 and _current_track_idx != clamped:
		_history.append(_current_track_idx)
		if _history.size() > 20:
			_history.pop_front()
	_current_track_idx = clamped
	_music_queue.erase(clamped)
	_music_player.stream = _music_streams[_current_track_idx]
	_music_player.volume_db = float(Catalog.TRACK_INFOS[_current_track_idx].get("gain_db", 0.0))
	_music_player.stream_paused = false
	if is_audio_output_active():
		_music_player.play()
	settings_changed.emit()
	if emit_toast:
		track_started.emit(_current_track_idx, get_current_track_name())


func skip_music_track() -> void:
	if music_mode == MusicMode.SELECT and not _music_streams.is_empty():
		play_track((_current_track_idx + 1) % _music_streams.size())
	else:
		_play_next_track()


func prev_music_track() -> void:
	if _music_streams.is_empty():
		return
	if get_music_position() > 3.0:
		seek_music(-get_music_position())
		return
	if music_mode == MusicMode.SHUFFLE and not _history.is_empty():
		var prev_idx: int = _history.pop_back()
		play_track(prev_idx, false)
	else:
		var count := _music_streams.size()
		var prev_idx := 0 if _current_track_idx < 0 else posmod(_current_track_idx - 1, count)
		play_track(prev_idx, false)


func _play_next_track() -> void:
	if _music_streams.is_empty():
		return

	var next_idx := 0
	var emit_toast := true
	match music_mode:
		MusicMode.SHUFFLE:
			if _music_queue.is_empty():
				for i in range(_music_streams.size()):
					_music_queue.append(i)
				_music_queue.shuffle()
				if _music_queue.size() > 1 and _music_queue[0] == _current_track_idx:
					var swap_i := randi_range(1, _music_queue.size() - 1)
					var tmp := _music_queue[0]
					_music_queue[0] = _music_queue[swap_i]
					_music_queue[swap_i] = tmp
			next_idx = _music_queue.pop_front()
		MusicMode.SELECT:
			if _current_track_idx >= 0:
				next_idx = _current_track_idx
				emit_toast = false
			else:
				next_idx = 0
		_:
			next_idx = 0 if _current_track_idx < 0 else (_current_track_idx + 1) % _music_streams.size()

	play_track(next_idx, true, emit_toast)


func _apply_all_buses() -> void:
	for ch_id in CHANNEL_ORDER:
		_apply_channel_bus(ch_id)


func _apply_channel_bus(channel_id: String) -> void:
	var bus_name: String = CHANNELS[channel_id]["bus"]
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		return
	var vol := get_channel_volume(channel_id)
	var muted := is_channel_muted(channel_id)
	var db := linear_to_db(maxf(vol, 0.0001))
	AudioServer.set_bus_volume_db(idx, db)
	AudioServer.set_bus_mute(idx, muted or vol <= 0.001)
