extends Area3D
## Предметы на улице с подробными моделями из примитивов: консервы с хлебом, бутылки воды,
## аптечка, коробка патронов, деревянный ящик. Подбираются при касании игрока.
## Под каждым предметом светится кольцо цвета типа, чтобы лут было видно издалека.

const RING_COLORS := {
	"food": Color(0.3, 0.9, 0.3),
	"water": Color(0.3, 0.65, 1.0),
	"medkit": Color(1.0, 0.3, 0.3),
	"ammo": Color(1.0, 0.85, 0.3),
	"crate": Color(1.0, 0.6, 0.2),
	"bandage": Color(0.92, 0.92, 0.88),
}

const MeshMerge := preload("res://scripts/mesh_merge.gd")

static var mat_cache := {}

var kind := "food"
var taken := false
var item: Node3D
var base_h := 0.1
var spin := true
var t := 0.0


func _ready() -> void:
	collision_mask = 1
	t = randf() * 6.0

	item = Node3D.new()
	add_child(item)
	match kind:
		"food":
			_build_food()
			item.scale = Vector3.ONE * 2.0
		"water":
			_build_water()
			item.scale = Vector3.ONE * 1.8
		"medkit":
			_build_medkit()
			item.scale = Vector3.ONE * 1.4
		"ammo":
			_build_ammo()
			item.scale = Vector3.ONE * 1.5
		"bandage":
			_build_bandage()
			item.scale = Vector3.ONE * 1.5
		"crate":
			_build_crate()
			base_h = 0.0
			spin = false

	# ящик из воздушного сброса должно быть видно издалека
	var view_range := 0.0 if kind == "crate" else 55.0
	MeshMerge.merge(item, "pickup_" + kind, [], view_range)

	# светящееся кольцо на земле
	var ring := StandardMaterial3D.new()
	var rc: Color = RING_COLORS[kind]
	ring.albedo_color = Color(rc.r, rc.g, rc.b, 0.35)
	ring.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cyl(self, 0.6, 0.6, 0.012, Vector3(0, 0.03, 0), ring)
	for c in get_children():
		if c is MeshInstance3D:
			c.visibility_range_end = view_range

	var cs := CollisionShape3D.new()
	var sph := SphereShape3D.new()
	sph.radius = 1.3 if kind == "crate" else 1.2
	cs.shape = sph
	add_child(cs)
	body_entered.connect(_on_body)


func _process(delta: float) -> void:
	t += delta
	if item:
		if spin:
			item.rotation.y += delta * 1.2
		item.position.y = base_h + sin(t * 2.0) * 0.04


func _on_body(body) -> void:
	if taken or not body.has_method("apply_item"):
		return
	taken = true
	body.apply_item(kind)
	queue_free()


# ---------- помощники ----------

func _mat(color: Color, metal: float = 0.0, rough: float = 0.8, alpha: float = 1.0) -> StandardMaterial3D:
	var key := "%s|%s|%s|%s" % [color, metal, rough, alpha]
	if mat_cache.has(key):
		return mat_cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color.r, color.g, color.b, alpha)
	m.metallic = metal
	m.roughness = rough
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_cache[key] = m
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _cyl(parent: Node3D, r_top: float, r_bottom: float, height: float, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bottom
	cm.height = height
	cm.radial_segments = 12
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


# ---------- модели ----------

func _can(pos: Vector3, label_col: Color) -> void:
	var tin := _mat(Color(0.75, 0.75, 0.78), 0.9, 0.35)
	var label := _mat(label_col, 0.0, 0.7)
	_cyl(item, 0.045, 0.045, 0.11, pos + Vector3(0, 0.055, 0), tin)
	_cyl(item, 0.0475, 0.0475, 0.07, pos + Vector3(0, 0.055, 0), label)
	_cyl(item, 0.047, 0.047, 0.008, pos + Vector3(0, 0.112, 0), tin)
	_cyl(item, 0.047, 0.047, 0.008, pos + Vector3(0, 0.004, 0), tin)
	_box(item, Vector3(0.022, 0.004, 0.012), pos + Vector3(0, 0.118, 0), tin)


func _build_food() -> void:
	var labels := [Color(0.8, 0.2, 0.15), Color(0.2, 0.55, 0.25), Color(0.9, 0.7, 0.1)]
	_can(Vector3(-0.08, 0, 0.02), labels[randi() % labels.size()])
	_can(Vector3(0.07, 0, 0.05), labels[randi() % labels.size()])
	# буханка хлеба
	var crust := _mat(Color(0.55, 0.33, 0.14), 0.0, 0.95)
	var crumb := _mat(Color(0.7, 0.5, 0.25), 0.0, 0.95)
	_box(item, Vector3(0.2, 0.07, 0.1), Vector3(0, 0.035, -0.13), crust)
	_box(item, Vector3(0.18, 0.04, 0.085), Vector3(0, 0.085, -0.13), crumb)
	for i in 3:
		_box(item, Vector3(0.012, 0.008, 0.07), Vector3(-0.05 + i * 0.05, 0.107, -0.13), crust, Vector3(0, 0.4, 0))


func _bottle(pos: Vector3) -> void:
	var plastic := _mat(Color(0.6, 0.8, 1.0), 0.0, 0.2, 0.55)
	var cap := _mat(Color(0.2, 0.45, 0.9), 0.0, 0.5)
	var label := _mat(Color(0.95, 0.95, 0.95), 0.0, 0.7)
	_cyl(item, 0.04, 0.04, 0.16, pos + Vector3(0, 0.08, 0), plastic)
	_cyl(item, 0.0415, 0.0415, 0.06, pos + Vector3(0, 0.09, 0), label)
	_cyl(item, 0.016, 0.04, 0.04, pos + Vector3(0, 0.18, 0), plastic)
	_cyl(item, 0.016, 0.016, 0.03, pos + Vector3(0, 0.215, 0), plastic)
	_cyl(item, 0.019, 0.019, 0.02, pos + Vector3(0, 0.24, 0), cap)


func _build_water() -> void:
	_bottle(Vector3(-0.06, 0, 0))
	_bottle(Vector3(0.06, 0, 0.03))
	# канистра рядом
	var jerry := _mat(Color(0.2, 0.45, 0.8), 0.0, 0.6)
	_box(item, Vector3(0.14, 0.18, 0.07), Vector3(0, 0.09, -0.13), jerry)
	_box(item, Vector3(0.05, 0.03, 0.04), Vector3(0.03, 0.2, -0.13), jerry)


func _build_medkit() -> void:
	var white := _mat(Color(0.93, 0.93, 0.93), 0.0, 0.6)
	var red := _mat(Color(0.85, 0.1, 0.1), 0.0, 0.6)
	var grey := _mat(Color(0.5, 0.5, 0.52), 0.6, 0.4)
	var dark := _mat(Color(0.1, 0.1, 0.1), 0.0, 0.7)
	_box(item, Vector3(0.34, 0.2, 0.12), Vector3(0, 0.1, 0), white)
	_box(item, Vector3(0.345, 0.012, 0.125), Vector3(0, 0.13, 0), dark)
	_box(item, Vector3(0.12, 0.025, 0.03), Vector3(0, 0.212, 0), dark)
	# красный крест спереди и сверху
	_box(item, Vector3(0.1, 0.03, 0.006), Vector3(0, 0.1, 0.063), red)
	_box(item, Vector3(0.03, 0.1, 0.006), Vector3(0, 0.1, 0.063), red)
	_box(item, Vector3(0.08, 0.006, 0.025), Vector3(0, 0.2, 0.0), red)
	for sx in [-1.0, 1.0]:
		_box(item, Vector3(0.03, 0.045, 0.012), Vector3(0.12 * sx, 0.13, 0.064), grey)


## Перевязка: белая упаковка бинта с красным крестом. Снимает рану на ноге.
func _build_bandage() -> void:
	var white := _mat(Color(0.94, 0.94, 0.92), 0.0, 0.7)
	var red := _mat(Color(0.85, 0.1, 0.1), 0.0, 0.6)
	_box(item, Vector3(0.3, 0.12, 0.2), Vector3(0, 0.07, 0), white)
	_box(item, Vector3(0.09, 0.03, 0.006), Vector3(0, 0.07, 0.102), red)
	_box(item, Vector3(0.03, 0.09, 0.006), Vector3(0, 0.07, 0.102), red)


func _build_ammo() -> void:
	var olive := _mat(Color(0.25, 0.3, 0.15), 0.5, 0.5)
	var grey := _mat(Color(0.5, 0.5, 0.52), 0.6, 0.4)
	var yellow := _mat(Color(0.95, 0.8, 0.15), 0.0, 0.6)
	var brass := _mat(Color(0.8, 0.6, 0.2), 0.9, 0.3)
	var copper := _mat(Color(0.7, 0.35, 0.15), 0.8, 0.4)
	_box(item, Vector3(0.3, 0.17, 0.12), Vector3(0, 0.085, 0), olive)
	_box(item, Vector3(0.31, 0.02, 0.125), Vector3(0, 0.17, 0), olive)
	_box(item, Vector3(0.12, 0.012, 0.02), Vector3(0, 0.186, 0), grey)
	_box(item, Vector3(0.14, 0.05, 0.004), Vector3(0, 0.09, 0.062), yellow)
	for sx in [-1.0, 1.0]:
		_box(item, Vector3(0.03, 0.06, 0.012), Vector3(0.1 * sx, 0.1, 0.064), grey)
	# патроны, лежащие перед коробкой
	for i in 3:
		var x := -0.08 + i * 0.08
		_cyl(item, 0.01, 0.01, 0.035, Vector3(x, 0.01, 0.13), brass, Vector3(0, 0, PI * 0.5))
		_cyl(item, 0.004, 0.01, 0.018, Vector3(x + 0.026, 0.01, 0.13), copper, Vector3(0, 0, -PI * 0.5))


func _build_crate() -> void:
	var wood := _mat(Color(0.5, 0.35, 0.2), 0.0, 0.95)
	var wood_dark := _mat(Color(0.3, 0.2, 0.1), 0.0, 0.95)
	var wood_light := _mat(Color(0.58, 0.42, 0.25), 0.0, 0.95)
	_box(item, Vector3(0.9, 0.7, 0.9), Vector3(0, 0.35, 0), wood)
	# швы между досками на всех гранях
	for y in [0.18, 0.35, 0.52]:
		_box(item, Vector3(0.92, 0.012, 0.92), Vector3(0, y, 0), wood_dark)
	# угловые стойки
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(item, Vector3(0.09, 0.74, 0.09), Vector3(0.45 * sx, 0.37, 0.45 * sz), wood_dark)
	# крышка
	_box(item, Vector3(0.96, 0.06, 0.96), Vector3(0, 0.73, 0), wood_light)
	# диагональные распорки спереди и сзади
	for sz in [-1.0, 1.0]:
		_box(item, Vector3(0.07, 0.9, 0.03), Vector3(0, 0.35, 0.46 * sz), wood_dark, Vector3(0, 0, 0.75))
		_box(item, Vector3(0.07, 0.9, 0.03), Vector3(0, 0.35, 0.46 * sz), wood_dark, Vector3(0, 0, -0.75))
