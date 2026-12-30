extends Node3D
## Сундук с лутом: подойди — крышка откинется и предметы выпрыгнут наружу.
## На новой волне сундук закрывается и наполняется снова.

const PickupScript := preload("res://scripts/pickup.gd")
const MeshMerge := preload("res://scripts/mesh_merge.gd")
const KINDS := ["food", "water", "medkit", "ammo", "ammo"]

var opened := false
var lid: Node3D
var lock_light: MeshInstance3D
var mat_glow: StandardMaterial3D
var drops: Array = []
var trigger_radius := 2.1   # в домах меньше, чтобы не открывался через стену


func _ready() -> void:
	var wood := _mat(Color(0.42, 0.25, 0.11), 0.0, 0.9)
	var wood_d := _mat(Color(0.24, 0.14, 0.06), 0.0, 0.95)
	var iron := _mat(Color(0.16, 0.16, 0.18), 0.8, 0.45)
	var gold := _mat(Color(0.85, 0.65, 0.2), 0.9, 0.3)

	# корпус: дно и четыре стенки, чтобы внутри было пусто
	_box(self, Vector3(1.1, 0.06, 0.7), Vector3(0, 0.08, 0), wood_d)
	for sz in [-1.0, 1.0]:
		_box(self, Vector3(1.1, 0.42, 0.06), Vector3(0, 0.3, 0.32 * sz), wood)
		_box(self, Vector3(1.12, 0.012, 0.064), Vector3(0, 0.26, 0.32 * sz), wood_d)
	for sx in [-1.0, 1.0]:
		_box(self, Vector3(0.06, 0.42, 0.58), Vector3(0.52 * sx, 0.3, 0), wood)
		# железные полосы и ножки
		_box(self, Vector3(0.08, 0.46, 0.73), Vector3(0.38 * sx, 0.3, 0), iron)
		for sz in [-1.0, 1.0]:
			_box(self, Vector3(0.1, 0.07, 0.1), Vector3(0.5 * sx, 0.035, 0.3 * sz), iron)
	_box(self, Vector3(0.14, 0.14, 0.03), Vector3(0, 0.42, 0.36), gold)

	# крышка на задней петле
	lid = Node3D.new()
	lid.position = Vector3(0, 0.51, -0.35)
	add_child(lid)
	_box(lid, Vector3(1.14, 0.08, 0.72), Vector3(0, 0.04, 0.35), wood)
	_box(lid, Vector3(1.1, 0.07, 0.56), Vector3(0, 0.11, 0.35), wood)
	_box(lid, Vector3(1.06, 0.05, 0.36), Vector3(0, 0.165, 0.35), wood_d)
	for sx in [-1.0, 1.0]:
		_box(lid, Vector3(0.08, 0.2, 0.75), Vector3(0.38 * sx, 0.09, 0.35), iron)
	_box(lid, Vector3(0.08, 0.12, 0.03), Vector3(0, 0.02, 0.725), gold)

	# огонёк: жёлтый — полный, тёмный — пустой
	mat_glow = StandardMaterial3D.new()
	mat_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_glow.albedo_color = Color(1.0, 0.85, 0.25)
	lock_light = _box(lid, Vector3(0.1, 0.05, 0.1), Vector3(0, 0.215, 0.35), mat_glow)
	# три десятка досок и полос склеиваются в несколько мешей
	MeshMerge.merge(self, "chest", [lock_light], 75.0)

	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.14, 0.62, 0.72)
	cs.shape = box
	cs.position.y = 0.31
	body.add_child(cs)
	add_child(body)

	var area := Area3D.new()
	area.collision_mask = 1
	var acs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = trigger_radius
	acs.shape = sph
	acs.position.y = 0.6
	area.add_child(acs)
	add_child(area)
	area.body_entered.connect(_on_body)


func _on_body(body) -> void:
	if opened or not body.has_method("apply_item"):
		return
	open()


func open() -> void:
	opened = true
	mat_glow.albedo_color = Color(0.18, 0.15, 0.08)
	create_tween().tween_property(lid, "rotation:x", -1.9, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# добавление узлов во время сигнала физики откладываем
	_spawn_loot.call_deferred()


func _spawn_loot() -> void:
	var count := randi_range(2, 3)
	var front := global_transform.basis.z
	var side := global_transform.basis.x
	for i in count:
		var p = PickupScript.new()
		p.kind = KINDS[randi() % KINDS.size()]
		var from := global_position + Vector3(0, 0.35, 0)
		var to := global_position + front * randf_range(1.0, 1.4) + side * (i - (count - 1) * 0.5) * 0.75
		to.y = global_position.y
		p.position = from
		get_parent().add_child(p)
		p.monitoring = false   # подобрать можно только после приземления
		drops.append(p)
		var tw: Tween = p.create_tween()
		tw.tween_interval(0.2 + i * 0.15)
		tw.tween_method(_fly.bind(p, from, to), 0.0, 1.0, 0.5)
		tw.tween_callback(p.set_deferred.bind("monitoring", true))


func _fly(k: float, p, from: Vector3, to: Vector3) -> void:
	p.position = from.lerp(to, k) + Vector3(0, sin(k * PI) * 0.9, 0)


## Закрыть и наполнить снова (старый неподобранный лут убирается).
func refill() -> void:
	if not opened:
		return
	for p in drops:
		if is_instance_valid(p):
			p.queue_free()
	drops.clear()
	opened = false
	mat_glow.albedo_color = Color(1.0, 0.85, 0.25)
	create_tween().tween_property(lid, "rotation:x", 0.0, 0.4)


func _mat(color: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metal
	m.roughness = rough
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi
