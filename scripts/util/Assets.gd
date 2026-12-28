# class_name Assets — статические утилиты для проверки/загрузки ассетов и примитивов.
# Обычный класс (не autoload): имеет уникальный class_name Assets.
# Правило 5: любой путь к ассету проверяется через Assets.exists(); игра не падает
# из-за отсутствующих ассетов — вызывающий код получает null или примитив.
class_name Assets
extends RefCounted


## Существует ли ресурс/файл по пути (res:// и user://).
static func exists(path: String) -> bool:
	if path.is_empty():
		return false
	if path.begins_with("res://"):
		# FileAccess.file_exists — сырые файлы (json), ResourceLoader.exists —
		# импортированные ресурсы (текстуры, звук) и сцены/скрипты.
		return FileAccess.file_exists(path) or ResourceLoader.exists(path)
	if path.begins_with("user://"):
		return FileAccess.file_exists(path)
	return ResourceLoader.exists(path)


## Загружает Texture2D; возвращает null, если файла нет или это не текстура.
static func load_tex(path: String) -> Texture2D:
	if not exists(path):
		return null
	var res: Resource = load(path)
	if res is Texture2D:
		return res as Texture2D
	return null


## Простой одноцветный материал для плейсхолдеров.
static func color_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	return mat


## Label с переопределённым размером шрифта (дефолтная тема).
static func make_label(text: String, size: int = 16) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size)
	return label


## Плейсхолдер-параллелепипед с цветным материалом (нет модели — есть примитив).
static func placeholder_mesh(size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.mesh = mesh
	mesh_instance.material_override = color_material(color)
	return mesh_instance
