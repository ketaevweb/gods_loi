# Autoload Audio — шины Music/SFX/Voice и проигрывание звука.
# Правила проекта: без class_name; обращение по имени Audio.
# Отсутствующий файл — тихо игнорируется (правило 5: путь проверяется через Assets.exists).
extends Node

const BUS_VOLUME_KEYS: Dictionary = {
	"Music": "vol_music",
	"SFX": "vol_sfx",
	"Voice": "vol_voice",
}

var _music_player: AudioStreamPlayer
var _sfx_player: AudioStreamPlayer
var _voice_player: AudioStreamPlayer


func _ready() -> void:
	_create_buses()
	_music_player = _make_player("MusicPlayer", "Music")
	_sfx_player = _make_player("SFXPlayer", "SFX")
	_voice_player = _make_player("VoicePlayer", "Voice")
	apply_volumes()
	Events.settings_changed.connect(apply_volumes)


func _create_buses() -> void:
	for bus_name in BUS_VOLUME_KEYS:
		var bus_title := String(bus_name)
		if AudioServer.get_bus_index(bus_title) == -1:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.get_bus_count() - 1, bus_title)


func _make_player(player_name: String, bus: String) -> AudioStreamPlayer:
	var player := AudioStreamPlayer.new()
	player.name = player_name
	player.bus = bus
	add_child(player)
	return player


# ---------- Публичное API ----------

func play_music(path_or_stream: Variant) -> void:
	var stream := _resolve_stream(path_or_stream)
	if stream == null:
		return
	# Не перезапускаем ту же мелодию.
	if _music_player.stream == stream and _music_player.playing:
		return
	_music_player.stream = stream
	_music_player.play()


func stop_music() -> void:
	_music_player.stop()


func play_sfx(path: String) -> void:
	var stream := _resolve_stream(path)
	if stream == null:
		return
	_sfx_player.stream = stream
	_sfx_player.play()


func play_voice(path: String) -> void:
	var stream := _resolve_stream(path)
	if stream == null:
		return
	_voice_player.stream = stream
	_voice_player.play()


## Применить громкости из Settings к шинам (подключено к Events.settings_changed).
func apply_volumes() -> void:
	for bus_name in BUS_VOLUME_KEYS:
		var bus_title := String(bus_name)
		var idx := AudioServer.get_bus_index(bus_title)
		if idx == -1:
			continue
		var linear := clampf(float(Settings.get_value(String(BUS_VOLUME_KEYS[bus_name]))), 0.0, 1.0)
		AudioServer.set_bus_volume_db(idx, _linear_to_db_safe(linear))
		AudioServer.set_bus_mute(idx, linear <= 0.001)


# ---------- Вспомогательное ----------

## Строка-путь проверяется через Assets.exists и грузится через load();
## готовый AudioStream passes through; всё остальное — null.
func _resolve_stream(source: Variant) -> AudioStream:
	if source is AudioStream:
		return source
	if source is String:
		var path := String(source)
		if not Assets.exists(path):
			return null
		var res: Resource = load(path)
		if res is AudioStream:
			return res as AudioStream
		return null
	return null


# -80 дБ вместо -inf при нуле (см. Settings._linear_to_db_safe).
func _linear_to_db_safe(linear: float) -> float:
	if linear <= 0.001:
		return -80.0
	return linear_to_db(linear)
