# class_name TurnQueue — очерёдность ходов (P6, RefCounted; промпт 2.2).
# МОДЕЛЬ ХОДОВ — РАУНДОВАЯ (решение P6, зафиксировано в STATUS): раунд → все
# живые ходят по одному разу в порядке инициативы → новый раунд (новая очередь).
# В мануале стр. 14 точной модели нет — выбрана стандартная turn-based модель.
# Сортировка: current_initiative DESC; тай-брейк — source_id ASC (детерминизм).
class_name TurnQueue
extends RefCounted

var _items: Array[BattleCombatant] = []
var _cursor: int = 0


## Строит очередь из живых участников (копия списка, сортировка на месте).
static func build(combatants: Array[BattleCombatant]) -> TurnQueue:
        var queue := TurnQueue.new()
        var living: Array[BattleCombatant] = []
        for c in combatants:
                if c != null and c.is_alive():
                        living.append(c)
        living.sort_custom(_compare)
        queue._items = living
        queue._cursor = 0
        return queue


## Инициатива DESC, затем source_id ASC (детерминизм при равных инициативах).
static func _compare(a: BattleCombatant, b: BattleCombatant) -> bool:
        if a.current_initiative != b.current_initiative:
                return a.current_initiative > b.current_initiative
        return a.source_id < b.source_id


## Следующий участник и сдвиг курсора; null — очередь кончилась.
func next() -> BattleCombatant:
        if _cursor >= _items.size():
                return null
        var actor := _items[_cursor]
        _cursor += 1
        return actor


## Посмотреть без сдвига (UI очереди).
func peek() -> BattleCombatant:
        if _cursor >= _items.size():
                return null
        return _items[_cursor]


## Остаток очереди (для отрисовки полосы хода, начиная с текущего).
func remaining() -> Array[BattleCombatant]:
        var out: Array[BattleCombatant] = []
        for i in range(_cursor, _items.size()):
                out.append(_items[i])
        return out


## Убирает павших из остатка очереди (курсор не двигается).
func remove_dead() -> void:
        for i in range(_items.size() - 1, _cursor - 1, -1):
                if i < _items.size() and _items[i] != null and not _items[i].is_alive():
                        _items.remove_at(i)


func is_empty() -> bool:
        return _cursor >= _items.size()


func size() -> int:
        return _items.size()
