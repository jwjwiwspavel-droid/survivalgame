extends Node3D
## Прилавок с гранатами. Подойдёшь — откроется лавка, купить можно за очки (очки даёт каждое убийство).

signal entered(stand)

const MeshMerge := preload("res://scripts/mesh_merge.gd")

var armed := true  # лавка откроется снова только после того, как игрок отойдёт


func _ready() -> void:
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.38, 0.24, 0.12)
	wood.roughness = 0.9
	var green := StandardMaterial3D.new()
	green.albedo_color = Color(0.2, 0.32, 0.18)
	green.roughness = 0.7
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.45, 0.47, 0.5)
	metal.metallic = 0.5
	metal.roughness = 0.5
	var olive := StandardMaterial3D.new()
	olive.albedo_color = Color(0.25, 0.3, 0.16)
	var sign_mat := StandardMaterial3D.new()
	sign_mat.albedo_color = Color(0.9, 0.7, 0.15)
	sign_mat.emission_enabled = true
	sign_mat.emission = Color(1.0, 0.7, 0.15)
	sign_mat.emission_energy_multiplier = 0.6

	_box(Vector3(1.5, 0.9, 0.9), Vector3(0, 0.45, 0), green)
	_box(Vector3(1.6, 0.08, 1.0), Vector3(0, 0.94, 0), wood)
	_box(Vector3(1.4, 0.06, 0.04), Vector3(0, 0.72, 0.46), metal)
	for i in 3:
		var s := SphereMesh.new()
		s.radius = 0.07
		s.height = 0.14
		s.radial_segments = 10
		s.rings = 5
		var mi := MeshInstance3D.new()
		mi.mesh = s
		mi.material_override = olive
		mi.position = Vector3(-0.42 + float(i) * 0.42, 1.04, 0.1)
		add_child(mi)
	_box(Vector3(1.2, 0.22, 0.02), Vector3(0, 1.3, 0.46), sign_mat)
	MeshMerge.merge(self, "shop")

	var label := Label3D.new()
	label.text = "ГРАНАТЫ"
	label.font_size = 40
	label.pixel_size = 0.006
	label.outline_size = 8
	label.modulate = Color(0.1, 0.08, 0.02)
	label.position = Vector3(0, 1.3, 0.475)
	add_child(label)

	var area := Area3D.new()
	area.collision_mask = 1
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(2.6, 2.0, 2.6)
	cs.shape = box
	cs.position.y = 1.0
	area.add_child(cs)
	add_child(area)
	area.body_entered.connect(_on_body)
	area.body_exited.connect(_on_exit)


func _box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _on_body(body) -> void:
	if armed and body.has_method("apply_item"):
		armed = false
		entered.emit(self)


func _on_exit(body) -> void:
	if body.has_method("apply_item"):
		armed = true
