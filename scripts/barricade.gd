extends Node3D
## Окно дома: сначала пустой проём, потом доски, потом укреплённые доски и стальные прутья.
## Заколоченное окно (уровень 1 и выше) закрывает проём: через него не видно внутрь и не пройти.
## Уровни: 0 — открыто, 1 — доски, 2 — двойные доски, 3 — стальные прутья.

const MAX_LEVEL := 3
const WIDTH := 2.0
const HEIGHT := 1.3
const DEPTH := 0.34   # толщина стены

var level := 0
var _wood: Array = []     # поперечные доски (уровень 1+)
var _cross: Array = []    # вертикальные доски (уровень 2+)
var _steel: Array = []    # стальные прутья (уровень 3)
var _body: StaticBody3D   # невидимая стена: есть только пока окно заколочено


func _ready() -> void:
	var wood := Color(0.42, 0.3, 0.18)
	var steel := Color(0.46, 0.48, 0.52)
	# три поперечные доски, центр окна в начале координат
	for y in [-0.55, 0.0, 0.55]:
		_wood.append(_box(Vector3(0.0, y, 0.0), Vector3(WIDTH, 0.2, 0.06), wood))
	for x in [-0.6, 0.6]:
		_cross.append(_box(Vector3(x, 0.0, 0.0), Vector3(0.16, HEIGHT, 0.07), wood))
	for x in [-0.7, -0.35, 0.0, 0.35, 0.7]:
		_steel.append(_box(Vector3(x, 0.0, 0.0), Vector3(0.05, HEIGHT, 0.08), steel))
	_steel.append(_box(Vector3(0.0, 0.0, 0.0), Vector3(WIDTH, 0.05, 0.08), steel))
	_refresh()


func set_level(value: int) -> void:
	level = clampi(value, 0, MAX_LEVEL)
	_refresh()


func _refresh() -> void:
	_show(_wood, level >= 1)
	_show(_cross, level >= 2)
	_show(_steel, level >= 3)
	# тело добавляем и убираем целиком: так физика видит изменение сразу
	if level >= 1 and _body == null:
		_body = StaticBody3D.new()
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(WIDTH, HEIGHT, DEPTH)
		col.shape = shape
		_body.add_child(col)
		add_child(_body)
	elif level == 0 and _body != null:
		remove_child(_body)
		_body.queue_free()
		_body = null


func _show(nodes: Array, on: bool) -> void:
	for n in nodes:
		n.visible = on


func _box(pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mi.material_override = mat
	add_child(mi)
	return mi
