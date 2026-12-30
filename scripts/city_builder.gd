extends Node3D

const VehicleModel := preload("res://scripts/vehicle_model.gd")
const SettingsScript := preload("res://scripts/settings.gd")
## Город: здания с окнами и дверями, магазины, больница, гаражи, дома, тротуары, разметка,
## фонари, деревья, машины, урны. Почти всё декоративное идёт в MultiMesh (один draw call на материал).
## Коллизии только у зданий, деревьев, машин, чтобы зомби не ходили сквозь них.

const BLOCK := 26.0
const CHUNK := 64.0   # город разбит на участки: невидимые не рисуются
const SIDEWALK_X := 5.25
const POLE_X := 5.6
const HOUSE_W := 11.0
const HOUSE_D := 9.0
const HOUSE_H := 3.4
const HOUSE_T := 0.3
# открытые дома: клетка квартала -> куда смотрит дверь (на ближайшую главную улицу)
const OPEN_BLOCKS := {
	Vector2i(1, 1): Vector3(-1, 0, 0), Vector2i(-1, -1): Vector3(1, 0, 0),
	Vector2i(1, -1): Vector3(0, 0, 1), Vector2i(-1, 1): Vector3(0, 0, -1),
	Vector2i(1, 2): Vector3(-1, 0, 0), Vector2i(1, -2): Vector3(-1, 0, 0),
	Vector2i(-1, 2): Vector3(1, 0, 0), Vector2i(-1, -2): Vector3(1, 0, 0),
	Vector2i(2, 1): Vector3(0, 0, -1), Vector2i(-2, 1): Vector3(0, 0, -1),
	Vector2i(2, -1): Vector3(0, 0, 1), Vector2i(-2, -1): Vector3(0, 0, 1),
}

var day_night  # нужен для ночной подсветки окон и фонарей
var houses: Array = []  # открытые дома: дверь, прямоугольник, места для лута
var block_kinds := {}   # клетка квартала -> тип: apartment, shop, garage, house, hospital, park
var _in_mat: StandardMaterial3D
var glow := 0.0
var low := false        # низкое качество: проще формы и мелочь не рисуется вдали
var _grain: Texture2D   # зернистая фактура поверхностей
var _lamps_on := true   # настоящие фонари на перекрёстке

var _solid_mat: StandardMaterial3D
var _win_mat: StandardMaterial3D
var _lamp_mat: StandardMaterial3D
var _xf := {}       # ключ материала -> Array[Transform3D]
var _cols := {}     # ключ материала -> Array[Color]
var _sph_xf: Array = []
var _sph_cols: Array = []
var _cyl_xf: Array = []
var _cyl_cols: Array = []
var _lights: Array = []
var _pool_xf: Array = []   # пятна света под фонарями
var _pools: Array = []
var _pool_mat: ShaderMaterial

# дешёвая имитация фонарей: мягкое пятно на земле вместо настоящего источника света
const POOL_SHADER := """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled, cull_disabled;
uniform float strength = 0.0;
varying float fade;
void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	fade = 1.0 - smoothstep(45.0, 100.0, distance(w, CAMERA_POSITION_WORLD));
}
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float a = pow(max(1.0 - r, 0.0), 1.6);
	ALBEDO = vec3(0.42, 0.30, 0.14) * a * strength * fade;
}
"""


func build() -> void:
	add_to_group("city")
	low = SettingsScript.quality == 0
	_make_materials()
	_body(Vector3(0, -0.5, 0), Vector3(400, 1, 400))
	_cube("solid", Vector3(0, -0.5, 0), Vector3(400, 1, 400), Color(0.2, 0.22, 0.16))
	_build_roads()
	for x in range(-5, 6):
		for z in range(-5, 6):
			if x == 0 or z == 0:
				continue
			var cell := Vector2i(x, z)
			if _build_special(cell):
				continue
			if OPEN_BLOCKS.has(cell):
				var center := Vector3(x * BLOCK, 0, z * BLOCK)
				_cube("solid", center + Vector3(0, 0.03, 0), Vector3(24, 0.04, 24), Color(0.22, 0.3, 0.14))
				_open_house(center, OPEN_BLOCKS[cell], houses.size() % 3)
			else:
				_build_block(Vector3(x * BLOCK, 0, z * BLOCK))
				_yard_details(Vector3(x * BLOCK, 0, z * BLOCK))
	_build_street_lights()
	_build_cars()
	_build_bins()
	_build_street_details()
	_build_roadside()
	_build_extras()
	_flush()
	_make_lights()


## Переопределяются в city_scenery.gd.
func _build_special(_cell: Vector2i) -> bool:
	return false


func _build_extras() -> void:
	pass


func _process(delta: float) -> void:
	if day_night == null or _win_mat == null:
		return
	var target := 1.0 if day_night.darkness() > 0.55 else 0.0
	glow = lerpf(glow, target, 1.5 * delta)
	_win_mat.emission_energy_multiplier = glow * 1.5
	_lamp_mat.emission_energy_multiplier = glow * 2.5
	for l in _lights:
		l.light_energy = glow * 2.2
		# погашенный фонарь всё равно считается для каждого объекта рядом, поэтому прячем
		l.visible = _lamps_on and glow > 0.02
	_pool_mat.set_shader_parameter("strength", glow)
	for pool in _pools:
		pool.visible = glow > 0.02


## То, что переключается на ходу: фактура поверхностей и фонари.
## Формы и дальность мелочи меняются после перезапуска игры.
func apply_quality(q: int) -> void:
	_lamps_on = q > 0
	var grain_on := q > 0
	if _solid_mat.uv1_triplanar != grain_on:
		# фактура стоит три выборки текстуры на каждый пиксель
		_solid_mat.uv1_triplanar = grain_on
		_solid_mat.albedo_texture = _grain if grain_on else null
		_solid_mat.albedo_color = Color.WHITE if grain_on else Color(0.84, 0.84, 0.84)


# ---------- низкоуровневые помощники ----------

func _make_materials() -> void:
	# внутренние поверхности домов слегка светятся, чтобы внутри не было черно
	_in_mat = StandardMaterial3D.new()
	_in_mat.vertex_color_use_as_albedo = true
	_in_mat.roughness = 0.95
	_in_mat.emission_enabled = true
	_in_mat.emission = Color(0.085, 0.07, 0.052)
	_solid_mat = StandardMaterial3D.new()
	_solid_mat.vertex_color_use_as_albedo = true
	_solid_mat.roughness = 0.9
	# зернистая фактура на всех поверхностях (асфальт, бетон, стены) без внешних картинок
	var noise := FastNoiseLite.new()
	noise.frequency = 0.03
	noise.fractal_octaves = 4
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.68, 0.68, 0.68))
	ramp.set_color(1, Color(1.0, 1.0, 1.0))
	var grain := NoiseTexture2D.new()
	grain.width = 256
	grain.height = 256
	grain.seamless = true
	grain.noise = noise
	grain.color_ramp = ramp
	_solid_mat.albedo_texture = grain
	_solid_mat.uv1_triplanar = true
	_solid_mat.uv1_world_triplanar = true
	_solid_mat.uv1_scale = Vector3(0.3, 0.3, 0.3)
	_grain = grain

	_win_mat = StandardMaterial3D.new()
	_win_mat.vertex_color_use_as_albedo = true
	_win_mat.roughness = 0.15
	_win_mat.metallic = 0.4
	_win_mat.emission_enabled = true
	_win_mat.emission = Color(1.0, 0.78, 0.45)
	_win_mat.emission_energy_multiplier = 0.0

	_lamp_mat = StandardMaterial3D.new()
	_lamp_mat.vertex_color_use_as_albedo = true
	_lamp_mat.roughness = 0.5
	_lamp_mat.emission_enabled = true
	_lamp_mat.emission = Color(1.0, 0.9, 0.6)
	_lamp_mat.emission_energy_multiplier = 0.0


## Добавляет куб в пачку (batch) нужного материала. Размер задаётся масштабом, mesh — единичный куб.
func _cube(key: String, pos: Vector3, size: Vector3, col: Color, rot: float = 0.0) -> void:
	if not _xf.has(key):
		_xf[key] = []
		_cols[key] = []
	_xf[key].append(Transform3D(Basis(Vector3.UP, rot) * Basis().scaled(size), pos))
	_cols[key].append(col)


## Невидимая коллизия (визуал отдельно через _cube).
func _body(pos: Vector3, size: Vector3) -> void:
	var sb := StaticBody3D.new()
	sb.position = pos
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	sb.add_child(cs)
	add_child(sb)


func _multi_chunked(mesh: Mesh, xforms: Array, colors: Array, mat: Material, shadows: bool = true, range_end: float = 0.0, chunk: float = CHUNK) -> void:
	var cells := {}
	for i in xforms.size():
		var origin: Vector3 = xforms[i].origin
		var cell := Vector2i(floori(origin.x / chunk), floori(origin.z / chunk))
		if not cells.has(cell):
			cells[cell] = []
		cells[cell].append(i)
	for cell in cells:
		var middle := Vector3((cell.x + 0.5) * chunk, 0.0, (cell.y + 0.5) * chunk)
		var part_xf: Array = []
		var part_col: Array = []
		for i in cells[cell]:
			var xf: Transform3D = xforms[i]
			xf.origin -= middle
			part_xf.append(xf)
			part_col.append(colors[i])
		var inst := _multi(mesh, part_xf, part_col, mat)
		inst.position = middle
		if not shadows:
			inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if range_end > 0.0:
			inst.visibility_range_end = range_end
			inst.visibility_range_end_margin = 4.0


func _multi(mesh: Mesh, xforms: Array, colors: Array, mat: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in xforms.size():
		mm.set_instance_transform(i, xforms[i])
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	add_child(mmi)
	return mmi


func _flush() -> void:
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	var mats := {"solid": _solid_mat, "window": _win_mat, "lamp": _lamp_mat, "inside": _in_mat, "tiny": _solid_mat}
	for key in _xf:
		match key:
			"tiny":
				# мелочь не отбрасывает тени и пропадает вдали
				_multi_chunked(unit, _xf[key], _cols[key], mats[key], false, 60.0 if low else 110.0, 32.0 if low else CHUNK)
			"inside":
				_multi_chunked(unit, _xf[key], _cols[key], mats[key], false, 60.0 if low else 0.0, 32.0 if low else CHUNK)
			"window", "lamp":
				# плоские накладки на стенах: их тени не видно
				_multi_chunked(unit, _xf[key], _cols[key], mats[key], false)
			_:
				_multi_chunked(unit, _xf[key], _cols[key], mats[key])
	var sph := SphereMesh.new()
	sph.radius = 1.0
	sph.height = 2.0
	sph.radial_segments = 6 if low else 8
	sph.rings = 3 if low else 4
	_multi_chunked(sph, _sph_xf, _sph_cols, _solid_mat)
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.5
	cyl.height = 1.0
	cyl.radial_segments = 8 if low else 12
	cyl.rings = 1
	_multi_chunked(cyl, _cyl_xf, _cyl_cols, _solid_mat)
	_flush_pools()


func _flush_pools() -> void:
	var quad := PlaneMesh.new()
	quad.size = Vector2(8.0, 8.0)
	var shader := Shader.new()
	shader.code = POOL_SHADER
	_pool_mat = ShaderMaterial.new()
	_pool_mat.shader = shader
	var white: Array = []
	white.resize(_pool_xf.size())
	white.fill(Color.WHITE)
	var first := get_child_count()
	_multi_chunked(quad, _pool_xf, white, _pool_mat, false, 110.0)
	for i in range(first, get_child_count()):
		_pools.append(get_child(i))


func _make_lights() -> void:
	# четыре фонаря на центральном перекрёстке; остальные фонари только светятся
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var l := OmniLight3D.new()
			l.position = Vector3(4.5 * sx, 5.5, 4.5 * sz)
			l.omni_range = 16.0
			l.light_color = Color(1.0, 0.85, 0.6)
			l.light_energy = 0.0
			l.shadow_enabled = false
			add_child(l)
			_lights.append(l)


# ---------- улицы ----------

func _build_roads() -> void:
	var asphalt := Color(0.13, 0.13, 0.14)
	_cube("solid", Vector3(0, 0.01, 0), Vector3(8, 0.04, 400), asphalt)
	_cube("solid", Vector3(0, 0.01, 0), Vector3(400, 0.04, 8), asphalt)

	# тротуары: по обе стороны каждой дороги, с разрывом на перекрёстке
	var sw := Color(0.55, 0.53, 0.5)
	for s in [-1.0, 1.0]:
		for t in [-1.0, 1.0]:
			_cube("solid", Vector3(102.75 * s, 0.1, SIDEWALK_X * t), Vector3(195.5, 0.2, 2.5), sw)
			_cube("solid", Vector3(SIDEWALK_X * t, 0.1, 102.75 * s), Vector3(2.5, 0.2, 195.5), sw)

	# разметка: пунктирные осевые линии
	var paint := Color(0.9, 0.9, 0.85)
	for k in range(-45, 46):
		var d := k * 4.0 + 2.0
		if absf(d) < 6.0:
			continue
		_cube("solid", Vector3(0, 0.05, d), Vector3(0.15, 0.02, 2.0), paint)
		_cube("solid", Vector3(d, 0.05, 0), Vector3(2.0, 0.02, 0.15), paint)

	# пешеходные переходы у перекрёстка
	for sg in [-1.0, 1.0]:
		for i in 5:
			_cube("solid", Vector3(-3.0 + i * 1.5, 0.05, sg * 7.5), Vector3(0.8, 0.02, 2.5), paint)


func _build_street_lights() -> void:
	for k in range(-14, 15):
		var t := k * 13.0
		if absf(t) < 7.0:
			continue
		for s in [-1.0, 1.0]:
			_street_pole(Vector3(POLE_X * s, 0, t), Vector3(-s, 0, 0), Vector3(1.2, 0.12, 0.12))
			_street_pole(Vector3(t, 0, POLE_X * s), Vector3(0, 0, -s), Vector3(0.12, 0.12, 1.2))


func _street_pole(base: Vector3, inward: Vector3, arm: Vector3) -> void:
	var metal := Color(0.22, 0.22, 0.24)
	_cube("solid", base + Vector3(0, 3.0, 0), Vector3(0.16, 6.0, 0.16), metal)
	_cube("solid", base + Vector3(0, 5.9, 0) + inward * 0.6, arm, metal)
	_cube("lamp", base + Vector3(0, 5.8, 0) + inward * 1.2, Vector3(0.5, 0.15, 0.5), Color(1.0, 0.95, 0.75))
	var spot := base + inward * 1.4
	_pool_xf.append(Transform3D(Basis.IDENTITY, Vector3(spot.x, 0.215, spot.z)))


func _build_bins() -> void:
	for i in 10:
		var s := -1.0 if randf() < 0.5 else 1.0
		var t := randf_range(-120.0, 120.0)
		if absf(t) < 8.0:
			continue
		var p: Vector3
		if i % 2 == 0:
			p = Vector3(4.6 * s, 0.5, t)
		else:
			p = Vector3(t, 0.5, 4.6 * s)
		_cube("solid", p, Vector3(0.7, 1.0, 0.7), Color(0.1, 0.35, 0.15))


func _build_cars() -> void:
	var paints := [Color(0.72, 0.09, 0.07), Color(0.86, 0.87, 0.88), Color(0.1, 0.25, 0.55), Color(0.35, 0.37, 0.4), Color(0.86, 0.45, 0.05), Color(0.08, 0.38, 0.26)]
	for i in 18:
		var col: Color = paints[randi() % paints.size()] * randf_range(0.8, 1.0)
		col.a = 1.0
		var t := randf_range(-115.0, 115.0)
		if absf(t) < 10.0:
			continue
		var s := -1.0 if randf() < 0.5 else 1.0
		var long_x := i % 2 == 1
		var base: Vector3
		if long_x:
			base = Vector3(t, 0, 3.6 * s)
		else:
			base = Vector3(3.6 * s, 0, t)
		_car(base, long_x, col, randf() < 0.4)


func _cyl(pos: Vector3, diameter: float, length: float, axis: int, col: Color) -> void:
	var b := Basis()
	if axis == 0:
		b = Basis(Vector3(0, 0, 1), PI * 0.5)
	elif axis == 2:
		b = Basis(Vector3(1, 0, 0), PI * 0.5)
	_cyl_xf.append(Transform3D(b * Basis().scaled(Vector3(diameter, length, diameter)), pos))
	_cyl_cols.append(col)


func _car(base: Vector3, long_x: bool, col: Color, wrecked: bool) -> void:
	var front := -1.0 if randf() < 0.5 else 1.0
	var type_name: String = VehicleModel.TYPES[randi() % VehicleModel.TYPES.size()]
	var yaw := PI * 0.5 if long_x else 0.0
	if front < 0.0:
		yaw += PI
	_vehicle(VehicleModel.car(type_name, col, wrecked), base, yaw + randf_range(-0.05, 0.05))

	# коллизия по габариту машины
	var size := Vector3(1.9, 1.6, 4.4)
	if long_x:
		size = Vector3(4.4, 1.6, 1.9)
	_body(base + Vector3(0, 0.8, 0), size)


func _vehicle(mesh: ArrayMesh, pos: Vector3, yaw: float) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = pos
	mi.rotation.y = yaw
	mi.visibility_range_end = 90.0 if low else 130.0
	add_child(mi)


# ---------- здания ----------

func _build_block(c: Vector3) -> void:
	var lot := randf() < 0.3
	var yard := Color(0.12, 0.12, 0.13) if lot else Color(0.2, 0.3, 0.14).lerp(Color(0.32, 0.28, 0.18), randf())
	_cube("solid", Vector3(c.x, 0.03, c.z), Vector3(24, 0.04, 24), yard)

	var roll := randf()
	var kind := "apartment"
	if roll < 0.35:
		_apartment(c)
	elif roll < 0.55:
		kind = "shop"
		_shop(c)
	elif roll < 0.7:
		kind = "garage"
		_garage(c)
	elif roll < 0.85:
		kind = "house"
		_house(c)
	else:
		kind = "hospital"
		_hospital(c)
	block_kinds[Vector2i(roundi(c.x / BLOCK), roundi(c.z / BLOCK))] = kind

	if randf() < 0.5:
		var sx := -1.0 if randf() < 0.5 else 1.0
		var sz := -1.0 if randf() < 0.5 else 1.0
		_tree(c + Vector3(10.5 * sx, 0, 10.5 * sz))


## Район в точке: больница, гараж, парк или обычный город. Улица относится к ближайшему кварталу.
func district_at(pos: Vector3) -> String:
	var cell := Vector2i(roundi(pos.x / BLOCK), roundi(pos.z / BLOCK))
	var kind: String = block_kinds.get(cell, "")
	if kind == "hospital" or kind == "garage" or kind == "park":
		return kind
	return "city"


func _wall_color() -> Color:
	var palette := [Color(0.5, 0.3, 0.25), Color(0.55, 0.55, 0.52), Color(0.7, 0.65, 0.5), Color(0.35, 0.42, 0.5), Color(0.6, 0.5, 0.4)]
	var base: Color = palette[randi() % palette.size()]
	return base * randf_range(0.8, 1.0)


func _apartment(c: Vector3) -> void:
	var floors := randi_range(4, 9)
	var size := Vector3(randf_range(10.0, 14.0), floors * 3.2 + 0.5, randf_range(10.0, 13.0))
	_building(c, size, _wall_color(), floors, "door")


func _shop(c: Vector3) -> void:
	var size := Vector3(randf_range(12.0, 15.0), 6.0, randf_range(9.0, 11.0))
	_building(c, size, _wall_color(), 2, "shop")
	# вывеска на фасаде
	var palette := [Color(0.9, 0.2, 0.2), Color(0.2, 0.7, 0.3), Color(0.2, 0.5, 0.9)]
	var sign_col: Color = palette[randi() % palette.size()]
	_cube("lamp", Vector3(c.x, size.y - 0.8, c.z + size.z * 0.5 + 0.1), Vector3(size.x * 0.7, 0.9, 0.15), sign_col)


func _garage(c: Vector3) -> void:
	_building(c, Vector3(14.0, 4.0, 10.0), _wall_color(), 1, "garage")


func _house(c: Vector3) -> void:
	_building(c, Vector3(9.0, 6.0, 8.0), _wall_color(), 2, "door")


func _hospital(c: Vector3) -> void:
	var size := Vector3(18.0, 13.3, 16.0)
	_building(c, size, Color(0.88, 0.88, 0.86), 4, "door")
	# красный крест на фасаде
	var front := c.z + size.z * 0.5 + 0.06
	_cube("solid", Vector3(c.x, 11.0, front), Vector3(3.0, 0.7, 0.1), Color(0.9, 0.1, 0.1))
	_cube("solid", Vector3(c.x, 11.0, front), Vector3(0.7, 3.0, 0.1), Color(0.9, 0.1, 0.1))


func _building(c: Vector3, size: Vector3, col: Color, floors: int, ground: String) -> void:
	var top := size.y
	var front := c.z + size.z * 0.5
	var back := c.z - size.z * 0.5
	var right := c.x + size.x * 0.5
	var left := c.x - size.x * 0.5

	_body(Vector3(c.x, size.y * 0.5, c.z), size)
	_cube("solid", Vector3(c.x, size.y * 0.5, c.z), size, col)
	# карниз
	_cube("solid", Vector3(c.x, top + 0.15, c.z), Vector3(size.x + 0.4, 0.3, size.z + 0.4), col * 0.7)

	# окна на всех четырёх фасадах; первый этаж — отдельно
	var x_n := maxi(2, int(size.x / 2.6))
	var z_n := maxi(2, int(size.z / 2.6))
	var win_col := Color(0.25, 0.32, 0.4)
	for f in range(1, floors):
		var y := f * 3.2 + 2.0
		for i in x_n:
			var x := left + (i + 0.5) * size.x / x_n
			_cube("window", Vector3(x, y, front + 0.04), Vector3(1.4, 1.7, 0.08), win_col)
			_cube("window", Vector3(x, y, back - 0.04), Vector3(1.4, 1.7, 0.08), win_col)
		for j in z_n:
			var z := back + (j + 0.5) * size.z / z_n
			_cube("window", Vector3(right + 0.04, y, z), Vector3(0.08, 1.7, 1.4), win_col)
			_cube("window", Vector3(left - 0.04, y, z), Vector3(0.08, 1.7, 1.4), win_col)

	# первый этаж
	match ground:
		"door":
			_cube("solid", Vector3(c.x, 1.1, front + 0.05), Vector3(1.3, 2.2, 0.1), Color(0.25, 0.15, 0.08))
		"shop":
			_cube("window", Vector3(c.x, 1.7, front + 0.04), Vector3(size.x * 0.8, 2.2, 0.08), Color(0.3, 0.5, 0.6))
			_cube("solid", Vector3(c.x, 3.3, front + 0.6), Vector3(size.x * 0.9, 0.12, 1.2), Color(0.5, 0.15, 0.12))
		"garage":
			_cube("solid", Vector3(c.x, 1.5, front + 0.05), Vector3(size.x * 0.5, 3.0, 0.1), Color(0.3, 0.3, 0.32))

	_facade_details(c, size, col, floors, ground)

	# кондиционеры на крыше
	if randf() < 0.6:
		var units := randi_range(1, 3)
		for _k in units:
			var ax := c.x + randf_range(-size.x * 0.3, size.x * 0.3)
			var az := c.z + randf_range(-size.z * 0.3, size.z * 0.3)
			_cube("solid", Vector3(ax, top + 0.8, az), Vector3(1.6, 1.0, 1.2), Color(0.6, 0.6, 0.62))


## Мелкие детали фасада: цоколь, пояса этажей, рамы, трубы, балконы, доски на окнах, антенна.
func _facade_details(c: Vector3, size: Vector3, col: Color, floors: int, ground: String) -> void:
	var front := c.z + size.z * 0.5
	var back := c.z - size.z * 0.5
	var left := c.x - size.x * 0.5
	var right := c.x + size.x * 0.5
	var trim := col * 0.6
	var metal := Color(0.25, 0.26, 0.28)

	# цоколь (полоса по низу спереди и сзади, с боков)
	_cube("solid", Vector3(left - 0.05, 0.3, c.z), Vector3(0.1, 0.6, size.z), trim)
	_cube("solid", Vector3(right + 0.05, 0.3, c.z), Vector3(0.1, 0.6, size.z), trim)
	_cube("solid", Vector3(c.x, 0.3, back - 0.05), Vector3(size.x, 0.6, 0.1), trim)

	# водосточные трубы по передним углам
	for x in [left + 0.2, right - 0.2]:
		_cube("solid", Vector3(x, size.y * 0.5, front + 0.1), Vector3(0.14, size.y, 0.14), metal)

	# пояса между этажами и подоконники
	var x_n := maxi(2, int(size.x / 2.6))
	for f in range(1, floors):
		var y := f * 3.2
		_cube("solid", Vector3(c.x, y + 0.4, front + 0.06), Vector3(size.x, 0.14, 0.12), trim)
		for i in x_n:
			var x := left + (i + 0.5) * size.x / x_n
			_cube("solid", Vector3(x, y + 1.08, front + 0.12), Vector3(1.6, 0.1, 0.22), Color(0.7, 0.68, 0.62))
			_cube("solid", Vector3(x, y + 2.0, front + 0.1), Vector3(0.07, 1.7, 0.05), trim)
			if randf() < 0.15:
				# окно заколочено досками
				_cube("solid", Vector3(x, y + 1.7, front + 0.13), Vector3(1.55, 0.24, 0.05), Color(0.4, 0.27, 0.14))
				_cube("solid", Vector3(x, y + 2.3, front + 0.13), Vector3(1.55, 0.24, 0.05), Color(0.35, 0.23, 0.12))

	# балконы на многоэтажках
	if ground == "door" and floors >= 4 and size.x < 16.0:
		for f in range(2, floors, 2):
			var y := f * 3.2 + 1.0
			var bx := left + size.x * 0.25
			_cube("solid", Vector3(bx, y, front + 0.55), Vector3(2.2, 0.14, 1.1), trim)
			_cube("solid", Vector3(bx, y + 0.9, front + 1.08), Vector3(2.2, 0.08, 0.06), metal)
			for k in 6:
				_cube("solid", Vector3(bx - 1.05 + k * 0.42, y + 0.45, front + 1.08), Vector3(0.05, 0.9, 0.05), metal)

	# крыльцо, ручка двери и козырёк над входом
	if ground == "door":
		_cube("solid", Vector3(c.x, 0.1, front + 0.5), Vector3(2.2, 0.2, 1.0), Color(0.45, 0.44, 0.42))
		_cube("solid", Vector3(c.x, 2.5, front + 0.45), Vector3(2.0, 0.12, 0.9), trim)
		_cube("solid", Vector3(c.x + 0.45, 1.1, front + 0.13), Vector3(0.08, 0.08, 0.08), Color(0.8, 0.65, 0.2))

	# антенна на крыше
	if randf() < 0.5:
		var ax := c.x + randf_range(-size.x * 0.3, size.x * 0.3)
		_cube("solid", Vector3(ax, size.y + 1.5, c.z), Vector3(0.08, 2.6, 0.08), metal)
		for k in 3:
			_cube("solid", Vector3(ax, size.y + 1.8 + k * 0.4, c.z), Vector3(0.9 - k * 0.2, 0.05, 0.05), metal)


## Детали улиц: мусор, трещины, пятна крови, люки, трава, гидранты, скамейки, баки, шины, блокпосты.
func _build_street_details() -> void:
	# плоские детали на дороге (без коллизий)
	for i in 260:
		var along := randf_range(-130.0, 130.0)
		var side := randf_range(-3.6, 3.6)
		var p := Vector3(side, 0.055, along)
		if i % 2 == 0:
			p = Vector3(along, 0.055, side)
		var turn := randf() * TAU
		var roll := randf()
		if roll < 0.35:
			# трещина из двух отрезков
			_cube("solid", p, Vector3(randf_range(0.8, 2.2), 0.01, 0.05), Color(0.04, 0.04, 0.04), turn)
			_cube("solid", p, Vector3(randf_range(0.4, 1.0), 0.01, 0.04), Color(0.04, 0.04, 0.04), turn + 0.8)
		elif roll < 0.6:
			_cube("solid", p, Vector3(0.3, 0.01, 0.22), Color(0.75, 0.73, 0.65), turn)
		elif roll < 0.9:
			_cube("solid", p + Vector3(0, 0.05, 0), Vector3(randf_range(0.1, 0.35), randf_range(0.06, 0.18), randf_range(0.1, 0.3)), Color(0.4, 0.38, 0.35), turn)
		else:
			_cyl(p, randf_range(0.5, 1.4), 0.012, 1, Color(0.22, 0.02, 0.02))

	# канализационные люки
	for k in range(-6, 7):
		if k == 0:
			continue
		_cyl(Vector3(1.8, 0.045, k * 19.0), 0.9, 0.02, 1, Color(0.2, 0.19, 0.18))
		_cyl(Vector3(k * 19.0, 0.045, -1.8), 0.9, 0.02, 1, Color(0.2, 0.19, 0.18))

	# пучки травы у тротуаров
	for i in 300:
		var along := randf_range(-130.0, 130.0)
		if absf(along) < 8.0:
			continue
		var side := randf_range(6.6, 11.0) * (1.0 if randf() < 0.5 else -1.0)
		var p := Vector3(side, 0.15, along)
		if i % 2 == 0:
			p = Vector3(along, 0.15, side)
		var green := Color(0.2, 0.38, 0.12) * randf_range(0.7, 1.3)
		for b in 3:
			_cube("solid", p + Vector3(b * 0.09 - 0.09, 0, 0), Vector3(0.05, randf_range(0.2, 0.45), 0.05), green, b * 1.1)

	# предметы на тротуарах (с коллизией)
	for i in 36:
		var along := randf_range(12.0, 120.0) * (1.0 if randf() < 0.5 else -1.0)
		var side := 6.1 * (1.0 if randf() < 0.5 else -1.0)
		var on_z := int(i / 4.0) % 2 == 0
		var p := Vector3(side, 0.2, along)
		if not on_z:
			p = Vector3(along, 0.2, side)
		match i % 4:
			0:
				_hydrant(p)
			1:
				_bench(p, on_z)
			2:
				_dumpster(p, on_z)
			3:
				_tires(p)

	# брошенные блокпосты на краю дороги
	for s in [-1.0, 1.0]:
		for k in 3:
			_barrier(Vector3(-3.2 + k * 1.3, 0.0, 42.0 * s))
			_barrier(Vector3(42.0 * s, 0.0, 3.2 - k * 1.3), true)


func _hydrant(p: Vector3) -> void:
	var red := Color(0.7, 0.1, 0.08)
	_cyl(p + Vector3(0, 0.35, 0), 0.32, 0.7, 1, red)
	_cyl(p + Vector3(0, 0.73, 0), 0.4, 0.1, 1, red * 0.8)
	_cyl(p + Vector3(0, 0.45, 0), 0.18, 0.52, 0, red * 0.8)
	_body(p + Vector3(0, 0.4, 0), Vector3(0.45, 0.8, 0.45))


func _bench(p: Vector3, on_z: bool) -> void:
	var wood := Color(0.42, 0.27, 0.13)
	var turn := PI * 0.5 if on_z else 0.0
	var leg := Vector3(0, 0, 0.7) if on_z else Vector3(0.7, 0, 0)
	_cube("solid", p + Vector3(0, 0.45, 0), Vector3(1.8, 0.08, 0.5), wood, turn)
	_cube("solid", p + Vector3(0, 0.8, 0), Vector3(1.8, 0.3, 0.06), wood, turn)
	for s in [-1.0, 1.0]:
		_cube("solid", p + leg * s + Vector3(0, 0.22, 0), Vector3(0.1, 0.45, 0.1), Color(0.15, 0.15, 0.16))
	var box := Vector3(0.5, 0.9, 1.8) if on_z else Vector3(1.8, 0.9, 0.5)
	_body(p + Vector3(0, 0.45, 0), box)


func _dumpster(p: Vector3, on_z: bool) -> void:
	var size := Vector3(1.0, 1.0, 1.9) if on_z else Vector3(1.9, 1.0, 1.0)
	var paint := Color(0.1, 0.25, 0.35)
	_cube("solid", p + Vector3(0, 0.6, 0), size, paint)
	_cube("solid", p + Vector3(0, 1.14, 0), size * Vector3(1.08, 0.1, 1.05), paint * 0.6)
	for k in 4:
		var off := Vector3(randf_range(-0.6, 0.6), 0.1, randf_range(-0.6, 0.6))
		_sph_xf.append(Transform3D(Basis().scaled(Vector3(0.25, 0.2, 0.25)), p + off + Vector3(0, 1.1 if k < 2 else 0.0, 0)))
		_sph_cols.append(Color(0.06, 0.06, 0.07))
	_body(p + Vector3(0, 0.6, 0), size)


func _tires(p: Vector3) -> void:
	for k in 3:
		var off := Vector3(randf_range(-0.08, 0.08), 0.13 + k * 0.24, randf_range(-0.08, 0.08))
		_cyl(p + off, 0.8, 0.22, 1, Color(0.05, 0.05, 0.06))
		_cyl(p + off + Vector3(0, 0.02, 0), 0.4, 0.22, 1, Color(0.18, 0.18, 0.19))
	_body(p + Vector3(0, 0.4, 0), Vector3(0.75, 0.8, 0.75))


func _barrier(p: Vector3, turned: bool = false) -> void:
	var size := Vector3(0.5, 0.8, 1.1) if turned else Vector3(1.1, 0.8, 0.5)
	_cube("solid", p + Vector3(0, 0.4, 0), size, Color(0.6, 0.6, 0.57))
	_cube("solid", p + Vector3(0, 0.62, 0), size * Vector3(1.03, 0.2, 1.03), Color(0.85, 0.65, 0.05))
	_body(p + Vector3(0, 0.4, 0), size)


func _tree(p: Vector3) -> void:
	# ствол — с коллизией, крона — декор
	_cube("solid", p + Vector3(0, 1.2, 0), Vector3(0.35, 2.4, 0.35), Color(0.3, 0.2, 0.12))
	_body(p + Vector3(0, 1.2, 0), Vector3(0.4, 2.4, 0.4))
	var r := randf_range(1.3, 2.1)
	_sph_xf.append(Transform3D(Basis().scaled(Vector3(r, r, r)), p + Vector3(0, 3.2, 0)))
	_sph_cols.append(Color(0.15, 0.35, 0.12) * randf_range(0.8, 1.2))


# ---------- открытые дома ----------
# Локальные координаты дома: lx — вправо от входа, lz — в сторону двери (+) или задней стены (-).

func _side_of(face: Vector3) -> Vector3:
	return Vector3(face.z, 0.0, -face.x)


func _hp(o: Vector3, face: Vector3, lx: float, y: float, lz: float) -> Vector3:
	return o + _side_of(face) * lx + face * lz + Vector3(0.0, y, 0.0)


## Куб в локальных координатах дома. solid = true добавляет коллизию.
func _hbox(o: Vector3, face: Vector3, lx: float, y: float, lz: float, w: float, h: float, d: float, col: Color, key: String = "inside", solid: bool = false) -> void:
	var size := Vector3(w, h, d)
	if absf(face.x) > 0.5:
		size = Vector3(d, h, w)
	var pos := _hp(o, face, lx, y, lz)
	_cube(key, pos, size, col)
	if solid:
		_body(pos, size)


## Стена вдоль lx (across = true) или вдоль lz, с проёмами [начало, конец, низ, верх].
func _wall_run(o: Vector3, face: Vector3, across: bool, fixed: float, from: float, to: float, holes: Array, outer: Color) -> void:
	var cur := from
	for hole in holes:
		_wall_piece(o, face, across, fixed, cur, hole[0], 0.0, HOUSE_H, outer)
		_wall_piece(o, face, across, fixed, hole[0], hole[1], 0.0, hole[2], outer)
		_wall_piece(o, face, across, fixed, hole[0], hole[1], hole[3], HOUSE_H, outer)
		cur = hole[1]
	_wall_piece(o, face, across, fixed, cur, to, 0.0, HOUSE_H, outer)


func _wall_piece(o: Vector3, face: Vector3, across: bool, fixed: float, a: float, b: float, y0: float, y1: float, outer: Color) -> void:
	if b - a < 0.05 or y1 - y0 < 0.05:
		return
	var inner := Color(0.72, 0.66, 0.54)
	var mid := (a + b) * 0.5
	var y := (y0 + y1) * 0.5
	var out := signf(fixed)
	var quarter := HOUSE_T * 0.25
	var half := HOUSE_T * 0.5
	# две половины: снаружи цвет фасада, изнутри — обои
	if across:
		_hbox(o, face, mid, y, fixed + out * quarter, b - a, y1 - y0, half, outer, "solid")
		_hbox(o, face, mid, y, fixed - out * quarter, b - a, y1 - y0, half, inner)
		_house_body(o, face, mid, y, fixed, b - a, y1 - y0, HOUSE_T)
	else:
		_hbox(o, face, fixed + out * quarter, y, mid, half, y1 - y0, b - a, outer, "solid")
		_hbox(o, face, fixed - out * quarter, y, mid, half, y1 - y0, b - a, inner)
		_house_body(o, face, fixed, y, mid, HOUSE_T, y1 - y0, b - a)


func _house_body(o: Vector3, face: Vector3, lx: float, y: float, lz: float, w: float, h: float, d: float) -> void:
	var size := Vector3(w, h, d)
	if absf(face.x) > 0.5:
		size = Vector3(d, h, w)
	_body(_hp(o, face, lx, y, lz), size)


func _window_frame(o: Vector3, face: Vector3, across: bool, fixed: float, mid: float, width: float) -> void:
	var trim := Color(0.85, 0.82, 0.74)
	var deep := HOUSE_T + 0.08
	for y in [1.0, 2.3]:
		if across:
			_hbox(o, face, mid, y, fixed, width + 0.12, 0.08, deep, trim, "solid")
		else:
			_hbox(o, face, fixed, y, mid, deep, 0.08, width + 0.12, trim, "solid")
	for s in [-0.5, 0.0, 0.5]:
		var at: float = mid + width * s
		if across:
			_hbox(o, face, at, 1.65, fixed, 0.06, 1.3, 0.08, trim, "solid")
		else:
			_hbox(o, face, fixed, 1.65, at, 0.08, 1.3, 0.06, trim, "solid")


func _open_house(c: Vector3, face: Vector3, variant: int) -> void:
	var o := c + face * 6.0   # дом придвинут к улице
	var col := _wall_color()
	var hw := HOUSE_W * 0.5
	var hd := HOUSE_D * 0.5
	var front := hd - HOUSE_T * 0.5
	var sidex := hw - HOUSE_T * 0.5

	_wall_run(o, face, true, front, -hw, hw, [[-4.2, -2.6, 1.0, 2.3], [-0.9, 0.9, 0.0, 2.5], [2.6, 4.2, 1.0, 2.3]], col)
	_wall_run(o, face, true, -front, -hw, hw, [], col)
	for s in [-1.0, 1.0]:
		_wall_run(o, face, false, sidex * s, -hd + HOUSE_T, hd - HOUSE_T, [[-0.9, 0.9, 1.0, 2.3]], col)
		_window_frame(o, face, false, sidex * s, 0.0, 1.8)
		_window_frame(o, face, true, front, 3.4 * s, 1.6)

	# крыша, потолок, труба, пол из досок
	_hbox(o, face, 0.0, HOUSE_H + 0.13, 0.0, HOUSE_W + 0.6, 0.26, HOUSE_D + 0.6, col * 0.55, "solid", true)
	_hbox(o, face, 0.0, HOUSE_H + 0.42, 0.0, HOUSE_W - 1.4, 0.32, HOUSE_D - 1.4, Color(0.42, 0.18, 0.12), "solid")
	_hbox(o, face, 0.0, HOUSE_H + 0.7, 0.0, HOUSE_W - 3.6, 0.26, HOUSE_D - 3.4, Color(0.38, 0.16, 0.1), "solid")
	_hbox(o, face, 3.5, HOUSE_H + 1.1, -1.5, 0.6, 1.4, 0.6, Color(0.4, 0.22, 0.18), "solid")
	_hbox(o, face, 0.0, HOUSE_H - 0.03, 0.0, HOUSE_W - 0.5, 0.04, HOUSE_D - 0.5, Color(0.8, 0.78, 0.72))
	_hbox(o, face, 0.0, 0.06, 0.0, HOUSE_W - 0.3, 0.04, HOUSE_D - 0.3, Color(0.45, 0.3, 0.17))
	for i in 9:
		_hbox(o, face, -4.8 + i * 1.2, 0.083, 0.0, 0.03, 0.006, HOUSE_D - 0.5, Color(0.25, 0.16, 0.09))
	# потолочная лампа
	_hbox(o, face, 0.0, HOUSE_H - 0.12, 0.0, 0.7, 0.1, 0.7, Color(1.0, 0.92, 0.7), "lamp")

	# вход: зелёная табличка, открытая дверь, крыльцо и дорожка к тротуару
	_hbox(o, face, 0.0, 2.85, hd + 0.08, 1.9, 0.4, 0.1, Color(0.2, 1.0, 0.35), "lamp")
	_hbox(o, face, -1.4, 1.25, hd + 0.07, 0.9, 2.45, 0.08, Color(0.3, 0.18, 0.09), "solid")
	_hbox(o, face, -1.1, 1.2, hd + 0.13, 0.1, 0.1, 0.06, Color(0.85, 0.7, 0.2), "solid")
	_hbox(o, face, 0.0, 0.07, hd + 0.6, 2.4, 0.08, 1.2, Color(0.5, 0.48, 0.45), "solid")
	_hbox(o, face, 0.0, 0.06, hd + 5.0, 1.6, 0.05, 8.0, Color(0.45, 0.43, 0.4), "solid")
	# заборчик у дорожки
	for s in [-1.0, 1.0]:
		for k in 7:
			_hbox(o, face, 2.0 * s + 0.6 * k * s, 0.45, hd + 2.2, 0.1, 0.9, 0.1, Color(0.6, 0.55, 0.45), "solid")
		_hbox(o, face, 3.8 * s, 0.65, hd + 2.2, 3.7, 0.08, 0.06, Color(0.6, 0.55, 0.45), "solid")

	match variant:
		0:
			_furnish_home(o, face)
		1:
			_furnish_shop(o, face)
		_:
			_furnish_storage(o, face)
	_house_details(o, face)

	# боковые окна: центр проёма и наружная нормаль стены (для заколачивания)
	var wins: Array = []
	for s in [-1.0, 1.0]:
		wins.append({"pos": _hp(o, face, sidex * s, 1.65, 0.0), "n": _side_of(face) * s})
	var size := Vector2(HOUSE_W, HOUSE_D)
	if absf(face.x) > 0.5:
		size = Vector2(HOUSE_D, HOUSE_W)
	houses.append({
		"face": face,
		"rect": Rect2(Vector2(o.x, o.z) - size * 0.5, size),
		"center": o,
		"windows": wins,
		"door": _hp(o, face, 0.0, 0.0, hd),
		"chest": _hp(o, face, 0.0, 0.08, -hd + HOUSE_T + 1.0),
		"loot": [_hp(o, face, -2.2, 0.08, 1.8), _hp(o, face, 2.2, 0.08, 1.8)],
	})


## Общие детали всех домов: плинтусы, дверная рама, шторы, стол с едой, полка с книгами,
## кухонная стойка, горшок с растением, фасадные мелочи. Без случайных чисел — мир одинаковый у всех игроков.
func _house_details(o: Vector3, face: Vector3) -> void:
	var skirt := Color(0.86, 0.84, 0.79)
	var wood := Color(0.4, 0.25, 0.13)
	var wood_dark := Color(0.28, 0.17, 0.09)
	var stone := Color(0.7, 0.7, 0.68)
	var hd := HOUSE_D * 0.5
	var hw := HOUSE_W * 0.5
	var inner_x := hw - HOUSE_T                # внутренняя стена по бокам
	var inner_z := hd - HOUSE_T                # внутренняя стена спереди и сзади

	# плинтусы у стен; у передней стены оставлен проём двери
	_hbox(o, face, 0.0, 0.1, -inner_z + 0.03, inner_x * 2.0 - 0.1, 0.2, 0.05, skirt)
	_hbox(o, face, -3.0, 0.1, inner_z - 0.03, 4.0, 0.2, 0.05, skirt)
	_hbox(o, face, 3.0, 0.1, inner_z - 0.03, 4.0, 0.2, 0.05, skirt)
	for s in [-1.0, 1.0]:
		_hbox(o, face, inner_x * s - 0.03 * s, 0.1, 0.0, 0.05, 0.2, inner_z * 2.0 - 0.1, skirt)
	# деревянный поручень на высоте пояса вдоль задней стены
	_hbox(o, face, 0.0, 1.05, -inner_z + 0.04, inner_x * 2.0 - 0.2, 0.06, 0.05, wood_dark)

	# розетка и выключатель
	_hbox(o, face, -3.8, 0.35, -inner_z + 0.04, 0.14, 0.14, 0.04, Color(0.92, 0.92, 0.9))
	_hbox(o, face, -1.4, 1.3, inner_z - 0.03, 0.12, 0.2, 0.04, Color(0.92, 0.92, 0.9))
	# часы на задней стене
	_cyl(_hp(o, face, 1.8, 2.6, -inner_z + 0.06), 0.42, 0.05, 2, Color(0.95, 0.94, 0.9))
	_cyl(_hp(o, face, 1.8, 2.6, -inner_z + 0.04), 0.46, 0.03, 2, wood_dark)

	# дверная рама с внутренней стороны
	for s in [-1.0, 1.0]:
		_hbox(o, face, 0.9 * s, 1.25, inner_z - 0.06, 0.1, 2.5, 0.12, wood_dark)
	_hbox(o, face, 0.0, 2.52, inner_z - 0.06, 2.0, 0.12, 0.12, wood_dark)

	# шторы на передних окнах: карниз и две ткани по бокам проёма
	for x in [-3.4, 3.4]:
		_hbox(o, face, x, 2.3, inner_z - 0.12, 2.2, 0.05, 0.05, Color(0.2, 0.2, 0.2))
		var fabric := Color(0.5, 0.2, 0.2) if x < 0.0 else Color(0.25, 0.4, 0.35)
		_hbox(o, face, x - 1.02, 1.6, inner_z - 0.14, 0.42, 1.4, 0.04, fabric)
		_hbox(o, face, x + 1.02, 1.6, inner_z - 0.14, 0.42, 1.4, 0.04, fabric)

	# горшок с растением в углу
	var pot := _hp(o, face, 4.3, 0.22, -3.5)
	_cyl(pot, 0.5, 0.44, 1, Color(0.6, 0.32, 0.2))
	_cyl(pot + Vector3(0, 0.25, 0), 0.4, 0.04, 1, Color(0.3, 0.2, 0.1))
	for k in 4:
		var a := float(k) * 1.57
		_hbox(o, face, 4.3 + cos(a) * 0.22, 0.9 + 0.12 * k, -3.5 + sin(a) * 0.22, 0.3, 0.5, 0.3, Color(0.18, 0.45, 0.2))

	# стол с двумя стульями, посуда, радио
	var tx := 0.8
	var tz := 2.6
	_hbox(o, face, tx, 0.74, tz, 1.8, 0.08, 1.1, wood, "inside", true)
	for lx in [tx - 0.75, tx + 0.75]:
		for lz in [tz - 0.42, tz + 0.42]:
			_hbox(o, face, lx, 0.36, lz, 0.07, 0.72, 0.07, wood_dark)
	for cz in [tz - 1.0, tz + 1.0]:
		_hbox(o, face, tx, 0.45, cz, 0.5, 0.07, 0.5, wood)
		_hbox(o, face, tx, 0.85, cz + (-0.23 if cz < tz else 0.23), 0.5, 0.8, 0.06, wood_dark)
		for lx in [tx - 0.2, tx + 0.2]:
			for lz in [cz - 0.18, cz + 0.18]:
				_hbox(o, face, lx, 0.22, lz, 0.05, 0.44, 0.05, wood_dark)
	_hbox(o, face, tx - 0.4, 0.8, tz - 0.1, 0.25, 0.03, 0.25, Color(0.92, 0.92, 0.9))
	_hbox(o, face, tx + 0.4, 0.8, tz + 0.2, 0.25, 0.03, 0.25, Color(0.92, 0.92, 0.9))
	_hbox(o, face, tx + 0.1, 0.9, tz - 0.25, 0.3, 0.16, 0.18, Color(0.12, 0.12, 0.13))
	_hbox(o, face, tx - 0.1, 0.87, tz + 0.3, 0.14, 0.2, 0.14, Color(0.2, 0.5, 0.75))

	# книжная полка на задней стене
	_hbox(o, face, -1.8, 1.0, -inner_z + 0.25, 1.7, 2.0, 0.5, wood_dark, "inside", true)
	var book_cols := [Color(0.7, 0.2, 0.15), Color(0.2, 0.4, 0.7), Color(0.85, 0.7, 0.2), Color(0.3, 0.55, 0.3), Color(0.8, 0.8, 0.75)]
	for row in [0.35, 0.95, 1.55]:
		for k in 6:
			_hbox(o, face, -2.55 + k * 0.25, row + 0.2, -inner_z + 0.5, 0.16, 0.36, 0.3, book_cols[(k + int(row * 3.0)) % book_cols.size()])

	# кухонная стойка у правой стены и полка над ней
	_hbox(o, face, 4.6, 0.45, 2.7, 0.75, 0.9, 2.4, wood, "inside", true)
	_hbox(o, face, 4.6, 0.93, 2.7, 0.82, 0.06, 2.45, stone)
	_hbox(o, face, 4.6, 0.96, 3.3, 0.5, 0.02, 0.6, Color(0.6, 0.62, 0.66))
	_hbox(o, face, 4.9, 1.9, 2.7, 0.2, 0.05, 2.0, wood_dark)
	for k in 3:
		_hbox(o, face, 4.9, 2.05, 2.1 + k * 0.6, 0.15, 0.2, 0.15, Color(0.85, 0.85, 0.82))

	# коробки и бутылки у входа — жилой вид, видно, что здесь живут
	_hbox(o, face, -3.8, 0.3, 3.6, 0.7, 0.6, 0.7, Color(0.62, 0.5, 0.32))
	_hbox(o, face, -3.8, 0.85, 3.6, 0.6, 0.5, 0.6, Color(0.55, 0.44, 0.28))
	_cyl(_hp(o, face, -2.6, 0.2, 3.4), 0.14, 0.4, 1, Color(0.2, 0.45, 0.25))
	_cyl(_hp(o, face, -2.9, 0.2, 3.9), 0.14, 0.4, 1, Color(0.5, 0.2, 0.15))

	# фасад: водосток, цветочный ящик, табличка с номером, козырёк над входом
	var fz := hd + 0.12
	for s in [-1.0, 1.0]:
		_hbox(o, face, (hw - 0.25) * s, 1.7, fz + 0.06, 0.1, 3.3, 0.1, Color(0.36, 0.36, 0.38))
	_hbox(o, face, 0.0, HOUSE_H - 0.12, fz + 0.14, HOUSE_W - 0.5, 0.1, 0.1, Color(0.36, 0.36, 0.38))
	_hbox(o, face, 0.0, 2.55, hd + 0.4, 2.6, 0.08, 0.8, Color(0.35, 0.15, 0.12))
	_hbox(o, face, 1.9, 1.95, hd + 0.08, 0.5, 0.26, 0.05, Color(0.92, 0.88, 0.72))
	for x in [-3.4, 3.4]:
		_hbox(o, face, x, 0.86, hd + 0.2, 1.8, 0.18, 0.3, wood)
		for k in 5:
			_hbox(o, face, x - 0.7 + k * 0.35, 1.02, hd + 0.2, 0.3, 0.18, 0.28, Color(0.2, 0.5, 0.22) if k % 2 == 0 else Color(0.8, 0.3, 0.4))


func _furnish_home(o: Vector3, face: Vector3) -> void:
	var sofa := Color(0.25, 0.35, 0.5)
	var wood := Color(0.4, 0.25, 0.13)
	_hbox(o, face, -0.2, 0.09, 0.2, 3.4, 0.02, 3.0, Color(0.55, 0.15, 0.12))
	# диван и столик
	_hbox(o, face, -4.6, 0.4, 0.3, 0.9, 0.5, 2.6, sofa, "inside", true)
	_hbox(o, face, -4.95, 0.85, 0.3, 0.25, 0.6, 2.6, sofa * 0.85)
	for s in [-1.0, 1.0]:
		_hbox(o, face, -4.6, 0.75, 0.3 + 1.25 * s, 0.9, 0.2, 0.2, sofa * 0.7)
	_hbox(o, face, -3.2, 0.45, 0.3, 0.7, 0.08, 1.2, wood, "inside", true)
	_hbox(o, face, -3.2, 0.52, 0.1, 0.12, 0.2, 0.12, Color(0.8, 0.8, 0.75))
	# тумба с телевизором
	_hbox(o, face, 4.75, 0.35, 0.5, 0.6, 0.6, 2.0, wood, "inside", true)
	_hbox(o, face, 4.85, 1.15, 0.5, 0.12, 0.85, 1.5, Color(0.05, 0.05, 0.06))
	_hbox(o, face, 4.77, 1.15, 0.5, 0.02, 0.7, 1.35, Color(0.12, 0.2, 0.28))
	# кровать и шкаф
	_hbox(o, face, 3.9, 0.3, -2.9, 2.3, 0.45, 1.6, wood, "inside", true)
	_hbox(o, face, 3.9, 0.6, -2.9, 2.2, 0.18, 1.5, Color(0.8, 0.8, 0.85))
	_hbox(o, face, 4.7, 0.76, -2.9, 0.5, 0.16, 1.1, Color(0.95, 0.95, 0.95))
	_hbox(o, face, 3.4, 0.72, -2.9, 1.3, 0.08, 1.55, Color(0.5, 0.2, 0.2))
	_hbox(o, face, -4.6, 1.15, -3.3, 1.0, 2.2, 1.4, wood * 0.8, "inside", true)
	_hbox(o, face, -4.08, 1.15, -3.3, 0.04, 2.0, 0.04, Color(0.1, 0.07, 0.04))
	# картины на задней стене
	for x in [-2.6, 2.4]:
		_hbox(o, face, x, 2.0, -4.2, 0.9, 0.65, 0.05, wood)
		_hbox(o, face, x, 2.0, -4.17, 0.75, 0.5, 0.03, Color(0.3, 0.55, 0.45))


func _furnish_shop(o: Vector3, face: Vector3) -> void:
	var metal := Color(0.45, 0.47, 0.5)
	var goods := [Color(0.8, 0.2, 0.15), Color(0.2, 0.55, 0.25), Color(0.9, 0.7, 0.1), Color(0.2, 0.35, 0.7), Color(0.85, 0.85, 0.8)]
	# стеллажи с товаром вдоль боковых стен
	for s in [-1.0, 1.0]:
		for y in [0.3, 0.95, 1.6]:
			_hbox(o, face, 4.9 * s, y, -1.9, 0.55, 0.06, 3.0, metal)
			for k in 8:
				if randf() < 0.75:
					var tall := randf_range(0.18, 0.38)
					_hbox(o, face, 4.9 * s, y + 0.03 + tall * 0.5, -3.2 + k * 0.37, 0.3, tall, 0.22, goods[randi() % goods.size()])
		for z in [-3.4, -0.4]:
			_hbox(o, face, 4.9 * s, 1.0, z, 0.6, 2.0, 0.08, metal * 0.8)
		_house_body(o, face, 4.9 * s, 1.0, -1.9, 0.6, 2.0, 3.1)
	# прилавок с кассой и холодильник
	_hbox(o, face, -3.4, 0.55, 0.3, 2.2, 0.95, 0.7, Color(0.5, 0.35, 0.2), "inside", true)
	_hbox(o, face, -3.4, 1.06, 0.3, 2.35, 0.08, 0.82, Color(0.75, 0.72, 0.68))
	_hbox(o, face, -3.9, 1.25, 0.3, 0.45, 0.3, 0.35, Color(0.12, 0.12, 0.13))
	_hbox(o, face, 2.8, 1.1, -3.85, 1.3, 2.1, 0.7, Color(0.85, 0.88, 0.9), "inside", true)
	_hbox(o, face, 2.8, 1.2, -3.47, 1.05, 1.6, 0.03, Color(0.35, 0.55, 0.65))
	for k in 6:
		_hbox(o, face, randf_range(-3.0, 3.0), 0.09, randf_range(-2.0, 3.0), 0.25, 0.02, 0.18, goods[randi() % goods.size()])


func _furnish_storage(o: Vector3, face: Vector3) -> void:
	var wood := Color(0.55, 0.4, 0.22)
	var metal := Color(0.3, 0.32, 0.36)
	# штабеля ящиков в задних углах
	for s in [-1.0, 1.0]:
		for spot in [[4.5, -3.5, 0.55], [3.5, -3.5, 0.55], [4.5, -2.5, 0.55], [4.45, -3.45, 1.55]]:
			var lx: float = spot[0] * s
			_hbox(o, face, lx, spot[2], spot[1], 0.95, 0.95, 0.95, wood * randf_range(0.8, 1.1), "inside", spot[2] < 1.0)
			_hbox(o, face, lx, spot[2], spot[1], 0.97, 0.1, 0.97, wood * 0.6)
	# бочки
	for k in 3:
		var pos := _hp(o, face, -4.6, 0.6, -0.6 + k * 0.95)
		_cyl(pos, 0.85, 1.1, 1, Color(0.15, 0.3, 0.45) if k != 1 else Color(0.55, 0.15, 0.1))
		_cyl(pos + Vector3(0, 0.3, 0), 0.9, 0.06, 1, metal)
	_house_body(o, face, -4.6, 0.6, 0.35, 0.95, 1.2, 2.9)
	# верстак с инструментами
	_hbox(o, face, 4.7, 0.9, 0.6, 0.8, 0.1, 2.4, wood * 0.8, "inside", true)
	for z in [-0.45, 1.65]:
		_hbox(o, face, 4.7, 0.45, z, 0.7, 0.85, 0.1, metal)
	_hbox(o, face, 4.6, 1.05, 0.2, 0.3, 0.18, 0.5, Color(0.7, 0.12, 0.1))
	_hbox(o, face, 4.6, 0.99, 1.2, 0.1, 0.06, 0.5, metal)
	_hbox(o, face, 5.18, 1.9, 0.6, 0.05, 0.8, 2.0, wood * 0.5)


# ---------- детали местности ----------

## Обочины двух главных улиц: ларьки, палатки, мешки с песком, бочки с огнём, остановки и щиты.
func _build_roadside() -> void:
	var slots := [17.0, 38.0, 44.0, 61.0, 77.0, 95.0, 114.0]
	var n := 0
	for arm in 4:
		var dir := 1.0 if arm % 2 == 0 else -1.0
		for along in slots:
			for s in [-1.0, 1.0]:
				var off: float = randf_range(10.4, 12.2) * s
				var p := Vector3(off, 0.0, along * dir)
				if arm >= 2:
					p = Vector3(along * dir, 0.0, off)
				# face смотрит на дорогу
				var face := Vector3(-s, 0, 0) if arm < 2 else Vector3(0, 0, -s)
				match n % 6:
					0:
						_kiosk(p, face)
					1:
						_tent(p, face)
					2:
						_sandbags(p, face)
					3:
						_fire_barrel(p, face)
					4:
						_bus_stop(p, face)
					_:
						_billboard(p, face)
				n += 1
	# обломки, камни и мусор между тротуаром и домами
	for i in 420:
		var along := randf_range(-135.0, 135.0)
		var off := randf_range(6.9, 13.5) * (1.0 if randf() < 0.5 else -1.0)
		var p := Vector3(off, 0.1, along) if i % 2 == 0 else Vector3(along, 0.1, off)
		var roll := randf()
		if roll < 0.35:
			var r := randf_range(0.08, 0.26)
			_sph_xf.append(Transform3D(Basis().scaled(Vector3(r, r * 0.7, r)), p))
			_sph_cols.append(Color(0.42, 0.41, 0.38) * randf_range(0.7, 1.2))
		elif roll < 0.6:
			var r := randf_range(0.3, 0.6)
			_sph_xf.append(Transform3D(Basis().scaled(Vector3(r, r * 0.8, r)), p + Vector3(0, r * 0.4, 0)))
			_sph_cols.append(Color(0.17, 0.3, 0.1) * randf_range(0.8, 1.3))
		elif roll < 0.8:
			_cube("solid", p, Vector3(randf_range(0.3, 1.0), 0.06, randf_range(0.1, 0.25)), Color(0.35, 0.24, 0.13), randf() * TAU)
		else:
			_cube("solid", p, Vector3(0.28, 0.015, 0.38), Color(0.75, 0.73, 0.68), randf() * TAU)
	_traffic_lights()


func _kiosk(p: Vector3, face: Vector3) -> void:
	var paints := [Color(0.2, 0.4, 0.55), Color(0.6, 0.25, 0.2), Color(0.3, 0.45, 0.25)]
	var col: Color = paints[randi() % paints.size()]
	_hbox(p, face, 0.0, 1.2, -0.2, 2.6, 2.4, 1.6, col, "solid", true)
	_hbox(p, face, 0.0, 1.45, 0.62, 2.0, 0.9, 0.06, Color(0.15, 0.22, 0.28), "window")
	_hbox(p, face, 0.0, 0.95, 0.75, 2.3, 0.1, 0.35, Color(0.7, 0.68, 0.62), "solid")
	for i in 7:
		_hbox(p, face, -1.2 + i * 0.4, 2.35, 0.95, 0.4, 0.08, 0.9, Color(0.9, 0.9, 0.85) if i % 2 == 0 else Color(0.75, 0.15, 0.1), "solid")
	_hbox(p, face, 0.0, 2.65, 0.4, 1.8, 0.4, 0.12, Color(1.0, 0.85, 0.3), "lamp")


func _tent(p: Vector3, face: Vector3) -> void:
	var cloth := Color(0.25, 0.32, 0.18)
	_hbox(p, face, 0.0, 0.55, 0.0, 2.8, 1.1, 2.0, cloth, "solid", true)
	_hbox(p, face, 0.0, 1.3, 0.0, 2.2, 0.42, 2.05, cloth * 0.9, "solid")
	_hbox(p, face, 0.0, 1.65, 0.0, 1.4, 0.3, 2.1, cloth * 0.8, "solid")
	_hbox(p, face, 0.0, 1.88, 0.0, 0.5, 0.18, 2.15, cloth * 0.7, "solid")
	_hbox(p, face, 0.0, 0.6, 1.02, 0.9, 1.15, 0.04, Color(0.06, 0.07, 0.05), "solid")
	_hbox(p, face, 1.9, 0.3, 0.6, 0.6, 0.6, 0.6, Color(0.45, 0.33, 0.18), "solid", true)
	_hbox(p, face, 1.9, 0.66, 0.6, 0.3, 0.12, 0.2, Color(0.25, 0.3, 0.15), "solid")


func _sandbags(p: Vector3, face: Vector3) -> void:
	var sack := Color(0.55, 0.48, 0.3)
	for row in 3:
		var count := 5 - row
		for i in count:
			var lx := (i - (count - 1) * 0.5) * 0.62
			_hbox(p, face, lx, 0.14 + row * 0.26, 0.0, 0.58, 0.25, 0.45, sack * randf_range(0.85, 1.1), "solid")
	_house_body(p, face, 0.0, 0.4, 0.0, 3.0, 0.8, 0.5)
	_hbox(p, face, 0.6, 0.35, -0.9, 0.5, 0.7, 0.5, Color(0.25, 0.3, 0.15), "solid", true)


func _fire_barrel(p: Vector3, face: Vector3) -> void:
	_cyl(p + Vector3(0, 0.5, 0), 0.8, 1.0, 1, Color(0.3, 0.14, 0.08))
	_cyl(p + Vector3(0, 0.75, 0), 0.84, 0.06, 1, Color(0.15, 0.15, 0.16))
	for i in 7:
		var off := Vector3(randf_range(-0.22, 0.22), 1.05 + randf() * 0.2, randf_range(-0.22, 0.22))
		_cube("lamp", p + off, Vector3(0.12, randf_range(0.2, 0.45), 0.12), Color(1.0, randf_range(0.35, 0.7), 0.05), randf() * TAU)
	_body(p + Vector3(0, 0.5, 0), Vector3(0.75, 1.0, 0.75))
	for s in [-1.0, 1.0]:
		_hbox(p, face, 1.5 * s, 0.25, 0.0, 0.4, 0.4, 1.4, Color(0.35, 0.23, 0.12), "solid", true)


func _bus_stop(p: Vector3, face: Vector3) -> void:
	var metal := Color(0.25, 0.27, 0.3)
	for s in [-1.0, 1.0]:
		_hbox(p, face, 1.6 * s, 1.25, -0.5, 0.1, 2.5, 0.1, metal, "solid", true)
		_hbox(p, face, 1.6 * s, 1.25, 0.6, 0.1, 2.5, 0.1, metal, "solid", true)
	_hbox(p, face, 0.0, 2.55, 0.05, 3.6, 0.1, 1.5, Color(0.15, 0.3, 0.45), "solid")
	_hbox(p, face, 0.0, 1.4, -0.55, 3.2, 1.5, 0.05, Color(0.3, 0.45, 0.55), "window")
	_hbox(p, face, 0.0, 0.5, -0.25, 2.6, 0.1, 0.45, Color(0.45, 0.3, 0.15), "solid", true)
	_hbox(p, face, 2.2, 2.3, 0.6, 0.5, 0.5, 0.06, Color(0.95, 0.8, 0.1), "solid")
	_hbox(p, face, 2.2, 1.1, 0.6, 0.07, 2.2, 0.07, metal, "solid")


func _billboard(p: Vector3, face: Vector3) -> void:
	var metal := Color(0.22, 0.22, 0.24)
	for s in [-1.0, 1.0]:
		_hbox(p, face, 1.5 * s, 1.6, 0.0, 0.18, 3.2, 0.18, metal, "solid", true)
	_hbox(p, face, 0.0, 3.9, 0.0, 4.4, 2.0, 0.15, Color(0.85, 0.82, 0.72), "solid")
	var paints := [Color(0.75, 0.15, 0.1), Color(0.15, 0.3, 0.6), Color(0.9, 0.6, 0.1)]
	_hbox(p, face, -0.9, 4.0, 0.09, 2.0, 1.4, 0.03, paints[randi() % paints.size()], "solid")
	for i in 4:
		_hbox(p, face, 1.1, 4.5 - i * 0.35, 0.09, randf_range(1.0, 1.7), 0.14, 0.03, Color(0.12, 0.12, 0.13), "solid")


func _traffic_lights() -> void:
	var metal := Color(0.18, 0.18, 0.2)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var p := Vector3(4.4 * sx, 0.0, 9.4 * sz)
			_cube("solid", p + Vector3(0, 1.6, 0), Vector3(0.14, 3.2, 0.14), metal)
			_cube("solid", p + Vector3(0, 3.5, 0), Vector3(0.34, 0.9, 0.34), metal)
			_cube("solid", p + Vector3(0, 3.78, 0.18 * sz), Vector3(0.18, 0.18, 0.04), Color(0.6, 0.05, 0.05))
			_cube("lamp", p + Vector3(0, 3.5, 0.18 * sz), Vector3(0.18, 0.18, 0.04), Color(1.0, 0.7, 0.05))
			_cube("solid", p + Vector3(0, 3.22, 0.18 * sz), Vector3(0.18, 0.18, 0.04), Color(0.05, 0.3, 0.08))
			_body(p + Vector3(0, 1.6, 0), Vector3(0.2, 3.2, 0.2))


## Мелочи во дворах закрытых зданий: кусты, забор, поддоны и баки.
func _yard_details(c: Vector3) -> void:
	for i in 9:
		var edge := randf_range(-11.0, 11.0)
		var side := 11.3 * (1.0 if randf() < 0.5 else -1.0)
		var p := c + (Vector3(edge, 0.3, side) if i % 2 == 0 else Vector3(side, 0.3, edge))
		var r := randf_range(0.4, 0.8)
		_sph_xf.append(Transform3D(Basis().scaled(Vector3(r, r * 0.75, r)), p))
		_sph_cols.append(Color(0.14, 0.28, 0.1) * randf_range(0.8, 1.3))
	var fz := -11.8 if randf() < 0.5 else 11.8
	for k in 17:
		_cube("solid", c + Vector3(-9.6 + k * 1.2, 0.55, fz), Vector3(0.12, 1.1, 0.12), Color(0.35, 0.28, 0.2))
	for y in [0.45, 0.85]:
		_cube("solid", c + Vector3(0, y, fz), Vector3(19.4, 0.08, 0.06), Color(0.4, 0.32, 0.22))
	_body(c + Vector3(0, 0.55, fz), Vector3(19.4, 1.1, 0.15))
	for k in randi_range(1, 3):
		var bp := c + Vector3(randf_range(-10.0, 10.0), 0.55, -fz * 0.92)
		_cyl(bp, 0.8, 1.1, 1, Color(0.2, 0.3, 0.2) * randf_range(0.8, 1.4))
		_body(bp, Vector3(0.75, 1.1, 0.75))


# ---------- обход домов для зомби ----------

## Куда идти из from, чтобы попасть в to: через дверь или вокруг угла дома.
func route(from: Vector3, to: Vector3) -> Vector3:
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	for h in houses:
		var r: Rect2 = h["rect"]
		var a_in := r.has_point(a)
		var b_in := r.has_point(b)
		if a_in and b_in:
			return to
		if a_in or b_in:
			var face: Vector3 = h["face"]
			var door: Vector3 = h["door"]
			var rel := from - door
			var fwd := rel.dot(face)
			var lat := rel.dot(_side_of(face))
			var in_way := absf(lat) < 0.7 and fwd > -1.4 and fwd < 1.7
			if a_in:
				return door + face * 1.4 if in_way else door - face * 1.2
			if in_way:
				return door - face * 1.2
			return _around(from, door + face * 1.4, r)
		if _crosses(a, b, r.grow(0.2)):
			return _around(from, to, r)
	return to


func _around(from: Vector3, goal: Vector3, r: Rect2) -> Vector3:
	var a := Vector2(from.x, from.z)
	var g := Vector2(goal.x, goal.z)
	var wall := r.grow(0.2)
	if not _crosses(a, g, wall):
		return goal
	var big := r.grow(1.0)
	var best := g
	var best_cost := 1.0e9
	for corner in [big.position, Vector2(big.end.x, big.position.y), big.end, Vector2(big.position.x, big.end.y)]:
		if a.distance_to(corner) < 0.7 or _crosses(a, corner, wall):
			continue
		var cost: float = a.distance_to(corner) + corner.distance_to(g)
		if _crosses(corner, g, wall):
			cost += 20.0
		if cost < best_cost:
			best_cost = cost
			best = corner
	return Vector3(best.x, from.y, best.y)


## Пересекает ли отрезок прямоугольник.
func _crosses(a: Vector2, b: Vector2, r: Rect2) -> bool:
	var d := b - a
	var t0 := 0.0
	var t1 := 1.0
	for axis in 2:
		if absf(d[axis]) < 0.0001:
			if a[axis] < r.position[axis] or a[axis] > r.end[axis]:
				return false
		else:
			var u: float = (r.position[axis] - a[axis]) / d[axis]
			var v: float = (r.end[axis] - a[axis]) / d[axis]
			t0 = maxf(t0, minf(u, v))
			t1 = minf(t1, maxf(u, v))
	return t0 < t1
