# test_modal_stack.gd — механика ModalStack (стек, pop/free, автоочистка).
# P3/P4 поведение: push ДОБАВЛЯЕТ в стек (подокна поверх окон — StatsWindow ->
# EquipmentWindow), top() — верхний, pop() free-ит верхний и возвращает пред.
extends RefCounted


func run_all() -> void:
	_test_push_top_order()
	_test_pop_frees_node()
	_test_double_push_guard()
	_test_null_push_guard()
	await _test_tree_exited_autoclean()


func _test_push_top_order() -> void:
	Assert.begin_case("modal_stack: push/top — вложенность работает (a, b)")
	var a := Node.new()
	var b := Node.new()
	ModalStack.push(a)
	Assert.assert_true(ModalStack.is_any_open(), "после push(a) стек не пуст")
	Assert.assert_eq(ModalStack.top(), a, "top() == a после push(a)")
	ModalStack.push(b)
	Assert.assert_eq(ModalStack.top(), b, "top() == b после push(b) — стек растёт")
	Assert.assert_eq(ModalStack._stack.size(), 2, "в стеке ровно 2 узла (P4-гнездование)")
	ModalStack.pop()
	Assert.assert_eq(ModalStack.top(), a, "после pop верхнего b остался a")
	ModalStack.pop()
	Assert.assert_false(ModalStack.is_any_open(), "стек пуст после двух pop")
	a.free()
	b.free()
	Assert.end_case()


func _test_pop_frees_node() -> void:
	Assert.begin_case("modal_stack: pop освобождает верхний узел")
	var a := Node.new()
	ModalStack.push(a)
	ModalStack.pop()
	Assert.assert_true(a.is_queued_for_deletion(), "pop() -> queue_free узла")
	a.free()
	Assert.end_case()


func _test_double_push_guard() -> void:
	Assert.begin_case("modal_stack: повторный push того же узла игнорируется")
	var a := Node.new()
	ModalStack.push(a)
	ModalStack.push(a)
	Assert.assert_eq(ModalStack._stack.size(), 1, "узел в стеке один раз")
	ModalStack.pop()
	a.free()
	Assert.end_case()


func _test_null_push_guard() -> void:
	Assert.begin_case("modal_stack: push(null) — warning, стек не меняется")
	var before := ModalStack._stack.size()
	ModalStack.push(null)
	Assert.assert_eq(ModalStack._stack.size(), before, "null не попал в стек")
	Assert.end_case()


func _test_tree_exited_autoclean() -> void:
	Assert.begin_case("modal_stack: tree_exited автоочистка — стек не «залипает»")
	var a := Node.new()
	var b := Node.new()
	add_to_tree(a)
	add_to_tree(b)
	ModalStack.push(a)
	ModalStack.push(b)
	b.free()  # узел ушёл мимо pop() — стек должен самоочиститься
	Assert.assert_eq(ModalStack.top(), a, "после free(b) верх — a (b вычищен)")
	a.free()
	Assert.assert_false(ModalStack.is_any_open(), "стек пуст после free обоих узлов")
	Assert.end_case()


func add_to_tree(node: Node) -> void:
	# Тестовый модуль — RefCounted, дерева не имеет; узлы добавляем к текущей сцене.
	Engine.get_main_loop().root.add_child(node)
