extends Node3D
## Место, откуда вылезает зомби: растущий холм земли, куски асфальта, трещины и комья.
## Меши создаются один раз и общие для всех.

const MeshKit := preload("res://scripts/meshkit.gd")

static var mound_mesh: ArrayMesh
static var slab_mesh: ArrayMesh
static var crack_mesh: ArrayMesh
static var clod_mesh: BoxMesh

var mound: MeshInstance3D
var cracks: MeshInstance3D
var slabs: Array = []
var slab_home: Array = []
var burst: CPUParticles3D
var dust: CPUParticles3D
var t := 0.0
var rise_time := 2.6


static func _make_meshes() -> void:
	if mound_mesh != null:
		return
	var soil := Color(0.23, 0.15, 0.09)
	var k := MeshKit.new()
	# неровный холм: сечения со случайным радиусом
	var sections := []
	var colors := []
	var radii := [0.82, 0.62, 0.44, 0.24]
	var heights := [0.0, 0.07, 0.13, 0.15]
	for s in 4:
		var sec := PackedVector3Array()
		for i in 18:
			var a := TAU * float(i) / 18.0
			var rr: float = float(radii[s]) * randf_range(0.82, 1.18)
			sec.append(Vector3(cos(a) * rr, float(heights[s]) + randf_range(-0.015, 0.02), sin(a) * rr))
		sections.append(sec)
		colors.append(soil if s % 2 == 0 else Color(0.3, 0.2, 0.12))
	k.skin(sections, colors, false, true)
	for i in 46:
		var a := randf() * TAU
		var rr := randf_range(0.3, 0.95)
		var sz := randf_range(0.03, 0.09)
		var p := Vector3(cos(a) * rr, sz * 0.4 + 0.1 * (1.0 - rr), sin(a) * rr)
		var b := Basis.from_euler(Vector3(randf() * 3.0, randf() * 3.0, randf() * 3.0))
		k.box(p, Vector3(sz, sz * 0.8, sz * 1.1), Color(0.26, 0.18, 0.11) if i % 3 != 0 else Color(0.17, 0.12, 0.08), sz * 0.2, b)
	k.mottle(0.45)
	mound_mesh = k.build(MeshKit.material(1.0))

	var ks := MeshKit.new()
	ks.box(Vector3.ZERO, Vector3(0.38, 0.09, 0.3), Color(0.2, 0.2, 0.21), 0.02)
	ks.box(Vector3(0.02, -0.07, 0.01), Vector3(0.32, 0.06, 0.25), Color(0.3, 0.22, 0.14), 0.02)
	ks.mottle(0.4)
	slab_mesh = ks.build(MeshKit.material(1.0))

	var kc := MeshKit.new()
	var dark := Color(0.035, 0.03, 0.028)
	for i in 9:
		var a := TAU * float(i) / 9.0 + randf_range(-0.2, 0.2)
		var p := Vector3(cos(a) * 0.5, 0.012, sin(a) * 0.5)
		for j in 3:
			var na := a + randf_range(-0.6, 0.6)
			var q := p + Vector3(cos(na), 0, sin(na)) * randf_range(0.18, 0.34)
			var side := Vector3(-(q.z - p.z), 0, q.x - p.x).normalized()
			var w0 := 0.035 * (1.0 - float(j) * 0.3)
			var w1 := 0.035 * (1.0 - float(j + 1) * 0.3) + 0.004
			kc.quad(p - side * w0, p + side * w0, q + side * w1, q - side * w1, dark, Vector3.UP)
			p = q
	crack_mesh = kc.build(MeshKit.material(1.0, 0.0, true))

	clod_mesh = BoxMesh.new()
	clod_mesh.size = Vector3(0.07, 0.06, 0.08)


func _ready() -> void:
	_make_meshes()
	cracks = _inst(crack_mesh)
	mound = _inst(mound_mesh)
	for i in 6:
		var s := _inst(slab_mesh)
		slabs.append(s)
		slab_home.append(Vector3.ZERO)
	var soil_mat := StandardMaterial3D.new()
	soil_mat.albedo_color = Color(0.25, 0.17, 0.1)
	burst = _particles(34, 1.1, soil_mat)
	burst.initial_velocity_min = 1.6
	burst.initial_velocity_max = 3.8
	burst.spread = 38.0
	var dust_mat := StandardMaterial3D.new()
	dust_mat.albedo_color = Color(0.42, 0.36, 0.28, 0.4)
	dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dust = _particles(14, 1.4, dust_mat)
	var puff := SphereMesh.new()
	puff.radius = 0.16
	puff.height = 0.32
	puff.radial_segments = 8
	puff.rings = 4
	dust.mesh = puff
	dust.spread = 85.0
	dust.initial_velocity_min = 0.4
	dust.initial_velocity_max = 1.1
	dust.gravity = Vector3(0, 0.2, 0)
	visible = false
	set_process(false)


func _inst(m: Mesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _particles(count: int, life: float, mat: Material) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.amount = count
	p.lifetime = life
	p.one_shot = true
	p.explosiveness = 0.75
	p.mesh = clod_mesh
	p.material_override = mat
	p.direction = Vector3.UP
	p.gravity = Vector3(0, -9.8, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.35
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.5
	p.position.y = 0.1
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func start(pos: Vector3, duration: float) -> void:
	global_position = pos
	rotation.y = randf() * TAU
	rise_time = duration
	t = 0.0
	visible = true
	for i in slabs.size():
		var a := TAU * float(i) / float(slabs.size()) + randf_range(-0.3, 0.3)
		var rr := randf_range(0.45, 0.72)
		slab_home[i] = Vector3(cos(a) * rr, 0.0, sin(a) * rr)
		var s: MeshInstance3D = slabs[i]
		s.scale = Vector3.ONE * randf_range(0.6, 1.15)
		s.rotation = Vector3(0, -a + randf_range(-0.4, 0.4), 0)
		s.position = slab_home[i]
	mound.scale = Vector3(0.2, 0.05, 0.2)
	cracks.scale = Vector3(0.2, 1.0, 0.2)
	burst.restart()
	dust.restart()
	set_process(true)


func _process(delta: float) -> void:
	t += delta
	var grow := clampf(t / 0.7, 0.0, 1.0)
	cracks.scale = Vector3(0.3 + grow * 0.9, 1.0, 0.3 + grow * 0.9)
	mound.scale = Vector3(0.3 + grow * 0.7, 0.15 + grow * 0.85, 0.3 + grow * 0.7)
	# куски асфальта поднимаются и наклоняются, дрожат, пока зомби лезет наружу
	var shake := 0.012 if t < rise_time * 0.75 else 0.0
	for i in slabs.size():
		var s: MeshInstance3D = slabs[i]
		var home: Vector3 = slab_home[i]
		var lift := clampf((t - 0.15 - float(i) * 0.07) / 0.45, 0.0, 1.0)
		s.position = home * (1.0 + lift * 0.18) + Vector3(randf_range(-shake, shake), lift * 0.09, randf_range(-shake, shake))
		s.rotation.z = lift * (0.35 + 0.08 * float(i % 3))
	if t > rise_time * 0.45 and t - delta <= rise_time * 0.45:
		burst.restart()
		dust.restart()
	# потом холм медленно уходит в землю
	if t > rise_time + 7.0:
		var sink := (t - rise_time - 7.0) / 2.0
		mound.scale = Vector3(1.0, maxf(0.05, 1.0 - sink), 1.0)
		for s in slabs:
			s.position.y = 0.09 - sink * 0.25
		if sink >= 1.0:
			visible = false
			set_process(false)
