# FixtureTool — golden saves (фикстуры) для тестов (P4.6, блок 4).
# Формат файла — РОВНО формат save_slot: {"version":1, "timestamp":"...",
# "game":{... Game.serialize() ...}} — load_fixture == «прочитать JSON и
# применить Game.deserialize без FileAccess на user://» (консистентность
# с реальными сейвами; решение P4.6).
#
# Файлы лежат в res://tests/fixtures/ (коммитятся в git, попадают в архив):
#   fixture_start          — new_game(12345): gold 100, day 1, 06:00, партия 4 lvl 1
#   fixture_ervin_14       — Ervin lvl 14, статы 30/10/18/45/21 (мануал, стр. 9)
#   fixture_mid_inventory  — Load ~26.0/65 kg (экипировка 16.5 + сумка 9.5)
#   fixture_p4_complete    — lvl 14 + предметы всех типов + артефакты надеты
#   fixture_old_p1_save    — сейв формата P1 (только id/level/hp/mp) + без
#                            rng_state/seed_applied — тест миграции
#
# Перегенерация: FixtureTool.generate_all() (детерминированно, seed=12345).
class_name FixtureTool
extends RefCounted

const FIXTURE_DIR: String = "res://tests/fixtures"
const NAMES: Array[String] = [
        "fixture_start",
        "fixture_ervin_14",
        "fixture_mid_inventory",
        "fixture_p4_complete",
        "fixture_old_p1_save",
]
const GENERATION_SEED: int = 12345


static func fixture_path(name: String) -> String:
        return "%s/%s.json" % [FIXTURE_DIR, name]


## Прочитать фикстуру и применить к Game. true — успех.
static func load_fixture(name: String) -> bool:
        var path := fixture_path(name)
        if not FileAccess.file_exists(path):
                push_warning("FixtureTool: фикстура не найдена: %s" % path)
                return false
        var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
        if not (parsed is Dictionary):
                push_warning("FixtureTool: фикстура %s — JSON не Dictionary" % name)
                return false
        var game_data: Variant = (parsed as Dictionary).get("game", null)
        if not (game_data is Dictionary):
                push_warning("FixtureTool: фикстура %s без секции game" % name)
                return false
        Game.deserialize(game_data)
        Events.game_loaded.emit()
        return true


## Сохранить ТЕКУЩЕЕ состояние Game в фикстуру (формат save_slot).
static func save_fixture(name: String) -> bool:
        var data := {
                "version": 1,
                "timestamp": Time.get_datetime_string_from_system(),
                "game": Game.serialize(),
        }
        return _write_fixture(name, data)


## Детерминированная перегенерация всех 5 фикстур (seed=12345, без randf()).
## write_to_disk=true — перезаписать res://tests/fixtures/*.json (каноническая
## генерация при изменении Game/Character); false — только построить данные
## в памяти (тест детерминизма не мутирует репозиторий).
## Возвращает массив [{"name": ..., "data": {...}}, ...] в порядке NAMES.
static func generate_all(write_to_disk: bool = true) -> Array:
        var built: Array = []
        # 1) Чистый старт новой игры.
        Game.new_game(GENERATION_SEED)
        built.append(_pack("fixture_start"))
        # 2) Ervin lvl 14 с цифрами мануала (стр. 9): ranks Apprentice/Adept —
        #    из characters.json (fighter start_xp 100) без ручной правки.
        Game.new_game(GENERATION_SEED)
        Game.set_active(1)
        Game.set_stats_for_test(14, 30, 10, 18, 45, 21)
        built.append(_pack("fixture_ervin_14"))
        # 3) Середина сумки: стартовая 3.5 + iron_sword 3.0 + wooden_shield 3.0
        #    = 9.5 kg сумка; Load = 16.5 + 9.5 = 26.0/65 kg.
        Game.new_game(GENERATION_SEED)
        Game.set_active(1)
        Game.get_active_character().add_to_inventory("iron_sword", 1)
        Game.get_active_character().add_to_inventory("wooden_shield", 1)
        built.append(_pack("fixture_mid_inventory"))
        # 4) «Всё, что дало P4»: lvl 14, предметы всех типов, артефакты надеты.
        Game.new_game(GENERATION_SEED)
        Game.set_active(1)
        Game.set_stats_for_test(14, 30, 10, 18, 45, 21)
        var ch := Game.get_active_character()
        ch.add_to_inventory("heal_potion", 2)        # potion
        ch.add_to_inventory("dried_meat", 2)         # food
        ch.add_to_inventory("herb_bloodroot", 5)     # ingredient
        ch.add_to_inventory("iron_sword", 1)         # weapon в сумке
        ch.add_to_inventory("leather_vest", 1)       # armor в сумке
        ch.add_to_inventory("ring_of_strength", 1)
        ch.equip_from_inventory("ring_of_strength")  # preferred_slot -> artifact1
        ch.add_to_inventory("amulet_of_focus", 1)
        ch.equip_from_inventory("amulet_of_focus")   # artifact2
        built.append(_pack("fixture_p4_complete"))
        # 5) Старый сейв P1: у персонажей только id/level/hp/mp; на уровне игры
        #    нет rng_state/seed_applied (проверка обеих ветвей миграции).
        Game.new_game(GENERATION_SEED)
        built.append(_pack_old_p1())
        if write_to_disk:
                for entry in built:
                        _write_fixture(String(entry["name"]), entry["data"])
        return built


static func _pack(name: String) -> Dictionary:
        return {
                "name": name,
                "data": {
                        "version": 1,
                        "timestamp": Time.get_datetime_string_from_system(),
                        "game": Game.serialize(),
                },
        }


static func _pack_old_p1() -> Dictionary:
        var packed := _pack("fixture_old_p1_save")
        var game_data: Dictionary = packed["data"]["game"]
        var party: Array = game_data.get("party", [])
        var stripped: Array = []
        for entry in party:
                if entry is Dictionary:
                        stripped.append({
                                "id": entry.get("id", ""),
                                "level": int(entry.get("hero_level", 1)),
                                "hp": int(entry.get("hp", 1)),
                                "mp": int(entry.get("mp", 0)),
                        })
        game_data["party"] = stripped
        game_data.erase("rng_state")
        game_data.erase("seed_applied")
        return packed


static func _write_fixture(name: String, data: Dictionary) -> bool:
        var path := fixture_path(name)
        # Каталог должен существовать: FileAccess.open(WRITE) папки не создаёт
        # (поймано первым прогоном P4.6 — фиксстуры молча не писались).
        if not DirAccess.dir_exists_absolute(FIXTURE_DIR):
                var err := DirAccess.make_dir_recursive_absolute(FIXTURE_DIR)
                if err != OK:
                        push_warning("FixtureTool: не удалось создать каталог %s (код %d)" % [FIXTURE_DIR, err])
                        return false
        var file := FileAccess.open(path, FileAccess.WRITE)
        if file == null:
                push_warning("FixtureTool: не удалось открыть %s на запись" % path)
                return false
        file.store_string(JSON.stringify(data, "\t"))
        return true
