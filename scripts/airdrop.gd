extends Node3D
## Айрдроп: ящик с припасами на парашюте. Падает с высоты, при ударе о землю громко шумит —
## на звук сбегаются зомби. Открывается, когда игрок подходит ближе 2.2 м.

const Hearing := preload("res://scripts/hearing.gd")
const FALL_SPEED := 6.0
const DROP_HEIGHT := 60.0
const OPEN_RANGE := 2.2

var landed := false
var opened := false
var player
var tree_ref
var t := 0.0
var _chute: Node3D
var _beacon: OmniLight3D
var _beam: MeshInstance3D
var _crate: Node3D


func _ready() -> void:
	_build()
	position.y = DROP_HEIGHT


func _build() -> void:
	_crate = Node3D.new()
	add_child(_crate)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.35, 0.42, 0.28)
	wood.roughness = 0.9
	var strap := StandardMaterial3D.new()
	strap.albedo_color = Color(0.12, 0.12, 0.1)
	var stripe := StandardMaterial3D.new()
	stripe.albedo_color = Color(0.9, 0.5, 0.15)
	stripe.emission_enabled = true
	stripe.emission = Color(0.9, 0.5, 0.15)
	stripe.emission_energy_multiplier = 0.4

	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.1, 0.9, 0.9)
	box.mesh = bm
	box.material_override = wood
	box.position = Vector3(0, 0.45, 0)
	_crate.add_child(box)
	for x in [-0.3, 0.3]:
		var band := MeshInstance3D.new()
		var bandm := BoxMesh.new()
		bandm.size = Vector3(0.1, 0.92, 0.92)
		band.mesh = bandm
		band.material_override = strap
		band.position = Vector3(x, 0.45, 0)
		_crate.add_child(band)
	var top := MeshInstance3D.new()
	var topm := BoxMesh.new()
	topm.size = Vector3(0.6, 0.04, 0.6)
	top.mesh = topm
	top.material_override = stripe
	top.position = Vector3(0, 0.92, 0)
	_crate.add_child(top)

	# парашют: сплющенная полусфера над ящиком и четыре стропа
	_chute = Node3D.new()
	add_child(_chute)
	var canopy := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 2.6
	sph.height = 2.4
	canopy.mesh = sph
	var canvas := StandardMaterial3D.new()
	canvas.albedo_color = Color(0.85, 0.82, 0.7)
	canopy.material_override = canvas
	canopy.position = Vector3(0, 6.0, 0)
	canopy.scale = Vector3(1.0, 0.45, 1.0)
	_chute.add_child(canopy)
	for a in [0.0, 1.57, 3.14, 4.71]:
		var line := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.03, 5.0, 0.03)
		line.mesh = lm
		line.material_override = strap
		line.position = Vector3(cos(a) * 1.2, 3.4, sin(a) * 1.2)
		_chute.add_child(line)

	# маячок: оранжевый свет и столб дыма, видно издалека
	_beacon = OmniLight3D.new()
	_beacon.light_color = Color(1.0, 0.55, 0.2)
	_beacon.light_energy = 3.0
	_beacon.omni_range = 14.0
	_beacon.position = Vector3(0, 1.4, 0)
	add_child(_beacon)
	_beam = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.12
	cm.bottom_radius = 0.4
	cm.height = 30.0
	_beam.mesh = cm
	var beam_mat := StandardMaterial3D.new()
	beam_mat.albedo_color = Color(1.0, 0.5, 0.2, 0.35)
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.emission_enabled = true
	beam_mat.emission = Color(1.0, 0.5, 0.2)
	_beam.material_override = beam_mat
	_beam.position = Vector3(0, 15.0, 0)
	add_child(_beam)


func _process(delta: float) -> void:
	t += delta
	if not landed:
		position.y = maxf(0.0, position.y - FALL_SPEED * delta)
		rotation.y += delta * 0.4
		_crate.rotation.z = sin(t * 2.0) * 0.08
		if position.y <= 0.0:
			_land()
		return
	# после приземления маячок мигает и тянет зомби на звук
	_beacon.light_energy = 2.2 + sin(t * 4.0) * 0.8
	_chute.visible = false
	if player != null and not opened:
		var d := Vector2(global_position.x - player.global_position.x, global_position.z - player.global_position.z).length()
		if d < OPEN_RANGE:
			opened = true


func _land() -> void:
	landed = true
	position.y = 0.0
	# удар о землю слышно далеко: зомби стягиваются к ящику
	if tree_ref != null:
		Hearing.emit(tree_ref, global_position, 60.0, true)


## Ящик открыт — уходит с улицы, маячок гаснет.
func consume() -> void:
	_beacon.visible = false
	_beam.visible = false
	queue_free()
