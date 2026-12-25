extends Node3D
## Граната: летит по дуге, отскакивает от земли и стен, взрывается через 2.4 секунды.

const Blast := preload("res://scripts/blast.gd")

const FUSE := 2.4
const GRAVITY := 14.0
const RADIUS := 6.0
const DAMAGE := 150.0

var vel := Vector3.ZERO
var fuse := FUSE
var done := false
var spin := Vector3.ZERO
var body: Node3D


func _ready() -> void:
	body = Node3D.new()
	add_child(body)
	var olive := StandardMaterial3D.new()
	olive.albedo_color = Color(0.25, 0.3, 0.16)
	olive.roughness = 0.6
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.1, 0.1, 0.1)
	dark.metallic = 0.6
	dark.roughness = 0.4
	var sm := SphereMesh.new()
	sm.radius = 0.055
	sm.height = 0.11
	sm.radial_segments = 12
	sm.rings = 6
	var ball := MeshInstance3D.new()
	ball.mesh = sm
	ball.material_override = olive
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(ball)
	var lever := BoxMesh.new()
	lever.size = Vector3(0.03, 0.09, 0.03)
	var l := MeshInstance3D.new()
	l.mesh = lever
	l.material_override = dark
	l.position = Vector3(0.0, 0.07, 0.0)
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(l)


## Бросок из точки from в направлении dir (обычно — взгляд игрока).
func throw(from: Vector3, dir: Vector3) -> void:
	global_position = from + dir * 0.6
	vel = dir * 13.0 + Vector3(0, 4.2, 0)
	spin = Vector3(randf_range(-14.0, 14.0), randf_range(-8.0, 8.0), randf_range(-14.0, 14.0))


func _process(delta: float) -> void:
	if done:
		return
	fuse -= delta
	if fuse <= 0.0:
		_explode()
		return
	vel.y -= GRAVITY * delta
	var nxt := global_position + vel * delta
	# стена: ищем препятствие на пути и отскакиваем от него
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position, nxt, 1)
	var player = get_tree().get_first_node_in_group("player")
	if player != null:
		q.exclude = [player.get_rid()]
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		var n: Vector3 = hit["normal"]
		nxt = hit["position"] + n * 0.04
		vel = (vel - n * 2.0 * vel.dot(n)) * 0.35
	# пол: отскок с потерей энергии
	if nxt.y < 0.05:
		nxt.y = 0.05
		if vel.y < 0.0:
			vel.y = -vel.y * 0.4
		vel.x *= 0.7
		vel.z *= 0.7
		if absf(vel.y) < 0.6:
			vel.y = 0.0
	global_position = nxt
	body.rotation += spin * delta * 0.3


func _explode() -> void:
	done = true
	Blast.detonate(get_tree(), get_parent(), global_position + Vector3(0, 0.1, 0), RADIUS, DAMAGE)
	queue_free()
