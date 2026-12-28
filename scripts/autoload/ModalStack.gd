# Autoload ModalStack — менеджер модальных окон и иерархии перехвата Esc.
# Правила проекта: без class_name; обращение по имени ModalStack.
#
# ИЕРАРХИЯ ПЕРЕХВАТА (мануал p.7, решение P3):
#   1) модальные окна (StatsWindow/OptionsWindow/SaveLoadWindow, будущее
#      InventoryWindow/DialogueWindow) — всегда верх стека; они обрабатывают
#      Esc/Alt+I первыми (дети TestBoot добавляются позже -> _unhandled_input
#      раньше) и вызывают get_viewport().set_input_as_handled();
#   2) EscMenu — открытие/закрытие;
#   3) свободный мир TestBoot (движение/камера/debug-клавиши).
# TestBoot и EscMenu ПЕРЕД обработкой "pause"/"stats" проверяют
# ModalStack.is_any_open() — если открыто окно выше, они игнорируют ввод:
# иерархия не зависит от порядка узлов (см. docs/STATUS.md, раздел «Иерархия»).
#
# Владелец времени жизни окна — стек: pop() делает queue_free верхнего узла.
# Окно при закрытии само вызывает pop() (оно гарантированно верхнее — см. выше),
# поэтому вкладывать окна нельзя (кроме будущих подтверждений).
extends Node

signal modal_changed(open: bool)

var _stack: Array[Node] = []


func push(node: Node) -> void:
        if node == null:
                push_warning("ModalStack.push: null-узел")
                return
        if _stack.has(node):
                push_warning("ModalStack.push: узел уже в стеке — %s" % node.name)
                return
        _stack.append(node)
        BlackBox.log("modal.push", {"name": String(node.name)})
        # Автоочистка: окно может исчезнуть мимо pop() (queue_free владельцем мира
        # при пересоздании, свободе сцены) — стек не «залипает».
        node.tree_exited.connect(_on_node_exited.bind(node))
        modal_changed.emit(true)


## Снимает и queue_free ВЕРХНИЙ узел стека. Тот, кто хочет закрыть конкретное
## окно, обязан быть уверенным, что оно верхнее (закрывают только по Esc/кнопке
## самого верхнего окна).
func pop() -> void:
        if _stack.is_empty():
                return
        var top: Node = _stack.pop_back()
        if is_instance_valid(top):
                BlackBox.log("modal.pop", {"name": String(top.name)})
                top.queue_free()
        modal_changed.emit(not _stack.is_empty())


func top() -> Node:
        if _stack.is_empty():
                return null
        return _stack[_stack.size() - 1]


func is_any_open() -> bool:
        return not _stack.is_empty()


## Убрать узел из стека без free (для «скрыть, но не уничтожать» — резерв).
func remove(node: Node) -> void:
        if node != null and _stack.has(node):
                _stack.erase(node)
                modal_changed.emit(not _stack.is_empty())


## Узел покинул дерево сам (free снаружи) — просто вычищаем из стека.
func _on_node_exited(node: Node) -> void:
        # node уже/free — связка .bind(node) остаётся валидной как ссылка для erase.
        _stack.erase(node)
        modal_changed.emit(not _stack.is_empty())
