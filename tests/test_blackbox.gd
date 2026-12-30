# test_blackbox.gd — журнал действий BlackBox (P4.6, блок 3).
# Формат строки: "[HH:MM:SS.mmm] event_name k1=v1 k2=v2"; кольцевой буфер
# MAX_LINES=500; файл user://blackbox.log пишется на каждый вызов; ротация
# .1 при >1 МБ на старте; интеграция Game/Character/ModalStack/TestBoot.
extends RefCounted

var world: Variant = null


func run_all() -> void:
        _test_log_creates_file()
        _test_format()
        _test_max_lines()
        _test_dump_tail()
        await _test_actions_logged()
        await _test_pickup_via_synthetic_input()
        _test_rotation()
        # ФИКС P12: await — без него мир освобождается 2 кадра СПУСТЯ модуль
        # (зомби-WorldRoot слушает Events.level_up и в manual mode открывает
        # LevelUpWindow за кадром).
        await _cleanup_world()


# ---------- Файл и формат ----------

func _test_log_creates_file() -> void:
        Assert.begin_case("blackbox: log() создаёт файл и пишет строку")
        BlackBox.clear()
        BlackBox.log("test.event")
        var path := "user://blackbox.log"
        Assert.assert_true(FileAccess.file_exists(path), "файл user://blackbox.log существует")
        var text := FileAccess.get_file_as_string(path)
        Assert.assert_true(text.contains("test.event"), "строка с событием в файле")
        Assert.end_case()


func _test_format() -> void:
        Assert.begin_case("blackbox: формат [HH:MM:SS.mmm] event k=v")
        BlackBox.clear()
        BlackBox.log("a", {"k": 1})
        var text := FileAccess.get_file_as_string("user://blackbox.log")
        var lines := text.strip_edges().split("\n")
        Assert.assert_eq(lines.size(), 1, "в файле одна строка после clear+log")
        var regex := RegEx.new()
        regex.compile("^\\[\\d{2}:\\d{2}:\\d{2}\\.\\d{3}\\] a k=1$")
        var line := String(lines[0])
        Assert.assert_true(regex.search(line) != null, "regex совпал для '%s'" % line)
        Assert.end_case()


# ---------- Буфер ----------

func _test_max_lines() -> void:
        Assert.begin_case("blackbox: 600 вызовов -> в файле не больше MAX_LINES=500, первая запись ушла")
        BlackBox.clear()
        for i in range(600):
                BlackBox.log("spam.i", {"i": i})
        var text := FileAccess.get_file_as_string("user://blackbox.log")
        var lines := text.strip_edges().split("\n")
        Assert.assert_true(lines.size() <= BlackBox.MAX_LINES,
                        "строк в файле %d <= 500" % lines.size())
        # Кольцо 500: первые 100 событий (i=0..99) вытеснены, i=100 — граница.
        Assert.assert_false(text.contains("i=99"), "первая запись (i=99) вытеснена из кольца")
        Assert.assert_true(text.contains("i=100"), "запись i=100 (граница кольца) на месте")
        Assert.assert_true(text.contains("i=599"), "последняя запись (i=599) на месте")
        Assert.end_case()


func _test_dump_tail() -> void:
        Assert.begin_case("blackbox: dump_tail(5) — 5 последних строк в правильном порядке")
        BlackBox.clear()
        for i in range(20):
                BlackBox.log("tail.i", {"i": i})
        var tail := BlackBox.dump_tail(5)
        var rows := tail.split("\n")
        Assert.assert_eq(rows.size(), 5, "ровно 5 строк")
        Assert.assert_true(String(rows[4]).contains("i=19"), "последняя строка — i=19")
        Assert.assert_true(String(rows[0]).contains("i=15"), "первая из хвоста — i=15")
        Assert.assert_true(BlackBox.dump_tail(1000).split("\n").size() == 20,
                        "dump_tail больше буфера — возвращает всё (20 строк)")
        Assert.end_case()


# ---------- Интеграция ----------

## new_game + equip через РЕАЛЬНЫЕ Game/Character — события в журнале.
func _test_actions_logged() -> void:
        Assert.begin_case("blackbox: интеграция — game.new_game/inv.add/equip в журнале")
        BlackBox.clear()
        Game.new_game(12345)
        Game.set_active(1)  # Ervin: оружие sword_rusty; заменим на iron_sword
        var ch := Game.get_active_character()
        Assert.assert_true(ch.add_to_inventory("iron_sword", 1), "pre: iron_sword в сумке")
        Assert.assert_true(ch.equip_from_inventory("iron_sword", "weapon"), "equip железного меча")
        var tail := BlackBox.dump_tail(50)
        Assert.assert_true(tail.contains("game.new_game"), "в журнале есть game.new_game")
        Assert.assert_true(tail.contains("inv.add"), "в журнале есть inv.add")
        Assert.assert_true(tail.contains("equip"), "в журнале есть equip")
        Assert.assert_true(tail.contains("item=iron_sword"), "в журнале есть item=iron_sword")
        # Вернём исходное оружие (unequip-путь тоже в журнале).
        Assert.assert_true(ch.unequip_to_inventory("weapon"), "unequip обратно")
        Assert.assert_true(BlackBox.dump_tail(10).contains("unequip"), "в журнале есть unequip")
        await _two_frames()
        Assert.end_case()


## E-подбор через Input.parse_input_event (открытие P4.5) — ground.pickup в журнале.
func _test_pickup_via_synthetic_input() -> void:
        Assert.begin_case("blackbox: подбор E-кнопкой (drop-предмет, P7) -> ground.pickup в журнале")
        BlackBox.clear()
        world = (load("res://scripts/world/WorldRoot.gd") as GDScript).new()
        Engine.get_main_loop().root.add_child(world)
        await _two_frames()
        var ch := Game.get_active_character()
        # P7 (BLOCK 0.4): iron_dagger переехал в сундук — на земле его нет.
        # Бросаем bread перед игроком и подбираем через dispatch/резерв.
        var before := ch.inventory.count_item("bread")
        world._on_inventory_drop("bread", 1)
        await _two_frames()
        # Реальный dispatch (работает в headless — открыто в P4.5); прямой вызов — резерв.
        var ev := InputEventAction.new()
        ev.action = StringName("interact")
        ev.pressed = true
        Input.parse_input_event(ev)
        await _two_frames()
        var delivered := ch.inventory.count_item("bread") == before + 1
        if not delivered:
                print("[INFO] parse_input_event не доставлен — резервный прямой вызов _try_pickup")
                world._try_pickup()
                await _two_frames()
        Assert.assert_eq(ch.inventory.count_item("bread"), before + 1, "bread подобран")
        Assert.assert_true(BlackBox.dump_tail(20).contains("ground.pickup"),
                        "в журнале есть ground.pickup")
        Assert.end_case()


# ---------- Ротация ----------

## Имитация «второго запуска с большим журналом»: пишем >1 МБ в файл, дергаем
## _ready() ещё раз — журнал уезжает в blackbox.log.1, текущий пуст.
func _test_rotation() -> void:
        Assert.begin_case("blackbox: ротация при старте, если журнал > 1 МБ")
        BlackBox.clear()
        var file := FileAccess.open("user://blackbox.log", FileAccess.WRITE)
        var chunk := "x".repeat(1024) + "\n"
        for i in range(1100):  # ~1.1 МБ
                file.store_line(chunk)
        file.close()
        BlackBox._ready()  # эмуляция нового запуска игры
        Assert.assert_true(FileAccess.file_exists("user://blackbox.log.1"),
                        "резервный файл blackbox.log.1 создан")
        Assert.assert_eq(FileAccess.get_file_as_string("user://blackbox.log"), "",
                        "текущий журнал начался с нуля")
        var reserve := FileAccess.get_file_as_string("user://blackbox.log.1")
        Assert.assert_true(reserve.length() > 1024 * 1024, "в резерве >1 МБ старых строк")
        # Убираем резерв, чтобы он не влиял на следующие тесты/запуски.
        DirAccess.remove_absolute(ProjectSettings.globalize_path("user://blackbox.log.1"))
        Assert.assert_false(FileAccess.file_exists("user://blackbox.log.1"), "резерв удалён после теста")
        Assert.end_case()


func _cleanup_world() -> void:
        if world != null and is_instance_valid(world):
                world.queue_free()
        await _two_frames()


func _two_frames() -> void:
        await Engine.get_main_loop().process_frame
        await Engine.get_main_loop().process_frame
