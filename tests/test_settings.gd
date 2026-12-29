# test_settings.gd — Settings.set_value пишет user://settings.json,
# load_settings() читает его обратно. После теста настройки восстанавливаются.
extends RefCounted


func run_all() -> void:
	Assert.begin_case("settings: set_value -> файл -> load_settings -> значение прочитано")
	# Снимок исходных значений для восстановления (не трогаем настройки пользователя).
	var saved: Dictionary = Settings.values.duplicate(true)
	# P9 (debounce 250 мс): файл пишется НЕ сразу, а по flush/таймеру.
	Settings.set_value("vol_music", 0.5)
	Settings.flush()
	Assert.assert_approx(float(Settings.get_value("vol_music")), 0.5, 0.001, "get_value вернул 0.5")
	# Файл записан сиюсекундно (известный техдолг: на каждое движение слайдера).
	var text := FileAccess.get_file_as_string(Settings.SETTINGS_PATH)
	var parsed: Variant = JSON.parse_string(text)
	Assert.assert_true(parsed is Dictionary, "settings.json разобран")
	if parsed is Dictionary:
		Assert.assert_approx(float(parsed.get("vol_music", -1.0)), 0.5, 0.001, "в файле 0.5")
	# Перезагрузка с диска читает то же значение.
	Settings.values.clear()
	Assert.assert_true(Settings.load_settings(), "load_settings: файл существует и валиден")
	Assert.assert_approx(float(Settings.get_value("vol_music")), 0.5, 0.001, "после load_settings 0.5")
	# Восстановление исходных значений и файла.
	Settings.values = saved.duplicate(true)
	Settings.save_settings()
	Assert.assert_approx(float(Settings.get_value("vol_music")), float(saved.get("vol_music", 0.8)), 0.001, "восстановлено исходное")
	Assert.end_case()
