extends Node3D
## Следы выстрелов: трассеры, искры и пыль на стенах, отверстия от пуль.
## Все объекты создаются один раз и переиспользуются (пул), поэтому нет нагрузки от new/free.

const TRACER_TIME := 0.06
const HOLE_LIFE := 25.0

var sparks: Array = []
var holes: Array = []
var tracers: Array = []
var tracer_left: Array = []
var spark_i := 0
var hole_i := 0
var tracer_i := 0
var hole_mesh: BoxMesh
var spark_mesh: BoxMesh
var hole_life: Array = []


func _ready() -> void:
	add_to_group("impacts")
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.03, 0.03, 0.035)
	dark.roughness = 1.0
	hole_mesh = BoxMesh.new()
	hole_mesh.size = Vector3(0.075, 0.075, 0.004)
	hole_mesh.material = dark
	for i in 40:
		var h := MeshInstance3D.new()
		h.mesh = hole_mesh
		h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		h.visible = false
		add_child(h)
		holes.append(h)
		hole_life.append(0.0)

	var hot := StandardMaterial3D.new()
	hot.albedo_color = Color(1.0, 0.6, 0.2)
	hot.emission_enabled = true
	hot.emission = Color(1.0, 0.5, 0.1)
	hot.emission_energy_multiplier = 3.0
	hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mesh = BoxMesh.new()
	spark_mesh.size = Vector3(0.018, 0.018, 0.018)
	spark_mesh.material = hot
	for i in 10:
		var p := CPUParticles3D.new()
		p.mesh = spark_mesh
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 1.0
		p.amount = 9
		p.lifetime = 0.28
		p.spread = 55.0
		p.initial_velocity_min = 1.2
		p.initial_velocity_max = 3.6
		p.gravity = Vector3(0, -9.8, 0)
		p.scale_amount_min = 0.4
		p.scale_amount_max = 1.2
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		sparks.append(p)

	var trace := StandardMaterial3D.new()
	trace.albedo_color = Color(1.0, 0.85, 0.5)
	trace.emission_enabled = true
	trace.emission = Color(1.0, 0.8, 0.4)
	trace.emission_energy_multiplier = 4.0
	trace.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var tm := BoxMesh.new()
	tm.size = Vector3(0.018, 0.018, 1.0)
	tm.material = trace
	for i in 12:
		var t := MeshInstance3D.new()
		t.mesh = tm
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		t.visible = false
		add_child(t)
		tracers.append(t)
		tracer_left.append(0.0)


func _process(delta: float) -> void:
	for i in tracers.size():
		if tracer_left[i] > 0.0:
			tracer_left[i] -= delta
			if tracer_left[i] <= 0.0:
				tracers[i].visible = false
	for i in holes.size():
		if hole_life[i] > 0.0:
			hole_life[i] -= delta
			if hole_life[i] <= 0.0:
				holes[i].visible = false


## След пули: от ствола до точки попадания.
func tracer(from: Vector3, to: Vector3) -> void:
	var len := from.distance_to(to)
	if len < 0.5:
		return
	var t: MeshInstance3D = tracers[tracer_i]
	tracer_left[tracer_i] = TRACER_TIME
	tracer_i = (tracer_i + 1) % tracers.size()
	var dir := (to - from).normalized()
	var up := Vector3.UP if absf(dir.y) < 0.95 else Vector3.FORWARD
	var basis := Basis.looking_at(dir, up)
	t.global_transform = Transform3D(basis * Basis().scaled(Vector3(1, 1, len)), (from + to) * 0.5)
	t.visible = true


## Попадание в стену, пол или предмет: искры и отверстие с нужной стороны поверхности.
func impact(pos: Vector3, normal: Vector3, hard: bool) -> void:
	if normal.length() < 0.5:
		normal = Vector3.UP
	var p: CPUParticles3D = sparks[spark_i]
	spark_i = (spark_i + 1) % sparks.size()
	p.global_position = pos + normal * 0.02
	p.direction = normal
	p.initial_velocity_max = 3.6 if hard else 1.8
	p.restart()

	var h: MeshInstance3D = holes[hole_i]
	hole_life[hole_i] = HOLE_LIFE
	hole_i = (hole_i + 1) % holes.size()
	var up := Vector3.UP if absf(normal.y) < 0.95 else Vector3.FORWARD
	var basis := Basis.looking_at(normal, up)
	h.global_transform = Transform3D(basis, pos + normal * 0.006)
	h.visible = true
