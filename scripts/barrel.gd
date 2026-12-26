extends StaticBody3D
## Взрывоопасная бочка: её можно расстрелять. Взрывается и поджигает соседние бочки и зомби рядом.

const Blast := preload("res://scripts/blast.gd")

const MAX_HP := 45.0
const RADIUS := 5.5
const DAMAGE := 130.0

var hp := MAX_HP
var broken := false
var last_headshot := false


func _ready() -> void:
	add_to_group("barrels")
	collision_layer = 1
	collision_mask = 1
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.72, 0.1, 0.06)
	red.roughness = 0.55
	red.metallic = 0.1
	var hoop := StandardMaterial3D.new()
	hoop.albedo_color = Color(0.08, 0.08, 0.09)
	hoop.metallic = 0.5
	hoop.roughness = 0.45
	var stripe := StandardMaterial3D.new()
	stripe.albedo_color = Color(1.0, 0.8, 0.1)
	stripe.emission_enabled = true
	stripe.emission = Color(1.0, 0.7, 0.1)
	stripe.emission_energy_multiplier = 0.4

	var body := CylinderMesh.new()
	body.top_radius = 0.36
	body.bottom_radius = 0.36
	body.height = 1.0
	body.radial_segments = 14
	_add(body, Vector3(0, 0.5, 0), red)
	for y in [0.15, 0.85]:
		var ring := CylinderMesh.new()
		ring.top_radius = 0.375
		ring.bottom_radius = 0.375
		ring.height = 0.05
		ring.radial_segments = 14
		_add(ring, Vector3(0, y, 0), hoop)
	var label := BoxMesh.new()
	label.size = Vector3(0.74, 0.3, 0.01)
	_add(label, Vector3(0, 0.5, -0.37), stripe)

	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 0.36
	shape.height = 1.0
	cs.shape = shape
	cs.position.y = 0.5
	add_child(cs)


func _add(mesh: Mesh, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


## Попадание пули: бочка тратит прочность; при нуле взрывается. Возвращает true, если взорвалась.
func take_hit(amount: float, at: Vector3 = Vector3.ZERO, _head_mult: float = 1.0, _shooter: int = 1, _source: Vector3 = Vector3.ZERO) -> bool:
	if broken:
		return false
	last_headshot = false
	hp -= amount
	if at != Vector3.ZERO:
		var imp = get_tree().get_first_node_in_group("impacts")
		if imp != null:
			imp.impact(at, Vector3.UP, true)
	if hp > 0.0:
		return false
	_detonate()
	return true


func _detonate() -> void:
	broken = true
	collision_layer = 0
	visible = false
	Blast.detonate(get_tree(), get_parent(), global_position + Vector3(0, 0.5, 0), RADIUS, DAMAGE)
	queue_free()
