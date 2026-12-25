extends Node3D
## Растяжка: ставится игроком на землю поперёк прохода. Наступил зомби или игрок — взрыв, растяжка пропадает.
## Проволока тянется по локальной оси X (длина 2.4 м), зомби и игрок срабатывают, пересекая её.

const ZombieScript := preload("res://scripts/zombie.gd")
const Blast := preload("res://scripts/blast.gd")
const HALF_LENGTH := 1.2
const HALF_DEPTH := 0.5
const RADIUS := 4.5
const DAMAGE := 110.0

var armed := true
var _t := 0.0
var _lamp: StandardMaterial3D


func _ready() -> void:
	add_to_group("traps")
	var metal := Color(0.62, 0.64, 0.68)
	var wood := Color(0.36, 0.26, 0.16)
	# два колышка по краям проволоки
	_box(Vector3(-HALF_LENGTH, 0.18, 0.0), Vector3(0.06, 0.36, 0.06), wood)
	_box(Vector3(HALF_LENGTH, 0.18, 0.0), Vector3(0.06, 0.36, 0.06), wood)
	# проволока и сама растяжка: тонкая, почти незаметная
	_box(Vector3(0.0, 0.14, 0.0), Vector3(HALF_LENGTH * 2.0, 0.012, 0.012), metal)
	# красный огонёк на колышке: виден игроку, так что растяжку можно обойти
	_lamp = StandardMaterial3D.new()
	_lamp.albedo_color = Color(0.9, 0.1, 0.08)
	_lamp.emission_enabled = true
	_lamp.emission = Color(1.0, 0.1, 0.05)
	_lamp.emission_energy_multiplier = 1.5
	var lamp_mesh := BoxMesh.new()
	lamp_mesh.size = Vector3(0.05, 0.05, 0.05)
	var mi := MeshInstance3D.new()
	mi.mesh = lamp_mesh
	mi.material_override = _lamp
	mi.position = Vector3(HALF_LENGTH, 0.4, 0.0)
	add_child(mi)


func _process(delta: float) -> void:
	if not armed:
		return
	_t += delta
	_lamp.emission_energy_multiplier = 0.8 + 1.2 * (0.5 + 0.5 * sin(_t * 4.0))
	if _someone_stepped():
		_explode()


## Наступил ли кто-то: активный зомби или игрок, пересекший проволоку.
func _someone_stepped() -> bool:
	var tree := get_tree()
	for z in tree.get_nodes_in_group("zombies"):
		if not z.active or z.dying or z.state == ZombieScript.State.EMERGE:
			continue
		if _touches(z.global_position):
			return true
	var p = tree.get_first_node_in_group("player")
	if p != null and _touches(p.global_position):
		return true
	return false


func _touches(pos: Vector3) -> bool:
	var rel := Vector3(pos.x - global_position.x, 0.0, pos.z - global_position.z)
	var along := rel.dot(global_transform.basis.x)
	var across := rel.dot(global_transform.basis.z)
	return absf(along) < HALF_LENGTH and absf(across) < HALF_DEPTH


func _explode() -> void:
	armed = false
	Blast.detonate(get_tree(), get_parent(), global_position + Vector3(0.0, 0.3, 0.0), RADIUS, DAMAGE)
	queue_free()


func _box(pos: Vector3, size: Vector3, color: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mi.material_override = mat
	add_child(mi)
