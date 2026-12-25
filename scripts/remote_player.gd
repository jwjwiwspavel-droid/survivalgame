extends Node3D
## Второй игрок в сети: фигура из блоков. На хосте это клиент (урон от зомби уходит ему по сети),
## на клиенте — хост. Положение и поза приходят снимками, между ними фигура плавно идёт.

const Netlink := preload("res://scripts/netlink.gd")
const Hearing := preload("res://scripts/hearing.gd")

var crouching := false
var concealed := false         # спрятан в укреплённом доме ночью: зомби его не видят
var tracks: Array = []         # следы второго игрока не передаются: зомби идут по своим
var speed := 0.0               # скорость по земле, м/с: для шагов и анимации
var target_pos := Vector3.ZERO
var target_yaw := 0.0
var placed := false            # первую позицию ставим сразу, без скольжения от нуля
var step_t := 0.0
var noise_t := 0.0
var body: Node3D
var legs: Array = []
var arms: Array = []


func _ready() -> void:
	add_to_group("remote_players")
	visible = false   # пока не пришёл первый снимок, фигуру не показываем
	body = Node3D.new()
	add_child(body)
	var cloth := _mat(Color(0.2, 0.32, 0.46))
	var pants := _mat(Color(0.14, 0.14, 0.16))
	var skin := _mat(Color(0.8, 0.6, 0.48))
	var hair := _mat(Color(0.12, 0.09, 0.07))
	var boots := _mat(Color(0.08, 0.07, 0.06))

	for sx in [-1.0, 1.0]:
		var leg := _joint(body, Vector3(0.14 * sx, 0.9, 0.0))
		_part(leg, Vector3(0.17, 0.85, 0.2), Vector3(0, -0.42, 0), pants)
		_part(leg, Vector3(0.18, 0.1, 0.26), Vector3(0, -0.88, -0.03), boots)
		legs.append(leg)
		var arm := _joint(body, Vector3(0.3 * sx, 1.38, 0.0))
		_part(arm, Vector3(0.12, 0.62, 0.13), Vector3(0, -0.31, 0), cloth)
		arms.append(arm)
	_part(body, Vector3(0.46, 0.62, 0.26), Vector3(0, 1.22, 0), cloth)
	_part(body, Vector3(0.3, 0.26, 0.24), Vector3(0, 1.6, 0), skin)
	_part(body, Vector3(0.34, 0.1, 0.26), Vector3(0, 1.74, 0), hair)
	# рюкзак и ствол на груди: чтобы фигуру было видно и понятно, что это живой игрок
	_part(body, Vector3(0.34, 0.36, 0.14), Vector3(0, 1.24, 0.18), _mat(Color(0.3, 0.26, 0.14)))
	_part(body, Vector3(0.06, 0.07, 0.5), Vector3(0.1, 1.3, -0.38), _mat(Color(0.1, 0.1, 0.11)))


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m


func _joint(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


func _part(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


## Снимок от другого компьютера: pos, yaw, crouch, conc, spd.
func apply_net(d: Dictionary) -> void:
	target_pos = d["pos"]
	target_yaw = d["yaw"]
	crouching = d["crouch"]
	concealed = d["conc"]
	speed = d["spd"]
	visible = true
	if not placed:
		placed = true
		global_position = target_pos
		rotation.y = target_yaw


func _process(delta: float) -> void:
	global_position = global_position.lerp(target_pos, minf(1.0, 14.0 * delta))
	rotation.y = lerp_angle(rotation.y, target_yaw, minf(1.0, 10.0 * delta))
	body.scale.y = lerpf(body.scale.y, 0.62 if crouching else 1.0, minf(1.0, 10.0 * delta))
	# шаги: ноги и руки качаются в такт
	if speed > 0.3:
		step_t += delta * speed * 2.2
	var s := sin(step_t) * minf(1.0, speed * 0.3)
	legs[0].rotation.x = s * 0.6
	legs[1].rotation.x = -s * 0.6
	arms[0].rotation.x = -s * 0.35
	arms[1].rotation.x = s * 0.35
	# хост слышит шаги второго игрока так же, как свои
	if Netlink.is_host() and speed > 0.6:
		noise_t -= delta
		if noise_t <= 0.0:
			noise_t = 0.35
			var radius := 8.0
			if crouching:
				radius = 2.5
			elif speed > 5.0:
				radius = 16.0
			Hearing.emit(get_tree(), global_position, radius)


## Урон приходит тому, чей это игрок: на хосте — клиенту по сети.
func take_damage(amount: float) -> void:
	if Netlink.is_host():
		Netlink.node.send_hurt(amount)
