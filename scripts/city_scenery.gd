extends "res://scripts/city_builder.gd"
## Окружение поверх базового города: ориентиры (заправка, парк, блокпост, площадка),
## таблички и граффити, брошенный транспорт, провода, лужи, мусор, деревья, дым и город на горизонте.

# особые кварталы: клетка -> куда повёрнут ориентир (к ближайшей главной улице)
const LANDMARKS := {
	Vector2i(1, 3): Vector3(-1, 0, 0),    # заправка
	Vector2i(-1, -3): Vector3(1, 0, 0),   # парк
	Vector2i(3, -1): Vector3(0, 0, 1),    # военный блокпост
	Vector2i(-3, 1): Vector3(0, 0, -1),   # детская площадка
}

# больница и площадь эвакуации — место финала
const HOSPITAL_CELL := Vector2i(-3, 2)
const SQUARE_CELL := Vector2i(-3, 3)

var fires: Array = []   # [позиция, размер]: огонь рисует ambience.gd
var _smoke_mesh: SphereMesh


func _build_special(cell: Vector2i) -> bool:
	if cell == HOSPITAL_CELL or cell == SQUARE_CELL:
		block_kinds[cell] = "hospital"
		var at := Vector3(cell.x * BLOCK, 0.0, cell.y * BLOCK)
		_cube("solid", at + Vector3(0, 0.03, 0), Vector3(24, 0.04, 24), Color(0.26, 0.27, 0.28))
		if cell == HOSPITAL_CELL:
			_hospital(at)
			_hospital_entrance(at)
		else:
			_evac_square(at)
		return true
	if not LANDMARKS.has(cell):
		return false
	var face: Vector3 = LANDMARKS[cell]
	if cell == Vector2i(-1, -3):
		block_kinds[cell] = "park"
	var c := Vector3(cell.x * BLOCK, 0.0, cell.y * BLOCK)
	_cube("solid", c + Vector3(0, 0.03, 0), Vector3(24, 0.04, 24), Color(0.21, 0.29, 0.14))
	var o := c + face * 3.0
	if cell == Vector2i(1, 3):
		_gas_station(o, face)
	elif cell == Vector2i(-1, -3):
		_park(o, face)
	elif cell == Vector2i(3, -1):
		_checkpoint(o, face)
	else:
		_playground(o, face)
	return true


func _build_extras() -> void:
	_street_surface()
	_power_lines()
	_street_trees()
	_vehicles()
	_litter()
	_skyline()
	_burning_wrecks()
	_story_marks()


# ---------- помощники ----------

## Куб снаружи в локальных координатах (lx — вбок, lz — в сторону face).
func _ob(o: Vector3, face: Vector3, lx: float, y: float, lz: float, w: float, h: float, d: float, col: Color, solid: bool = false) -> void:
	_hbox(o, face, lx, y, lz, w, h, d, col, "solid", solid)


func _text(text: String, pos: Vector3, face: Vector3, height: float, col: Color, shaded: bool = true) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 64
	label.pixel_size = height / 64.0
	label.modulate = col
	label.outline_size = 10
	label.outline_modulate = Color(0.0, 0.0, 0.0, 0.85)
	label.shaded = shaded
	label.double_sided = false
	label.position = pos
	label.rotation.y = atan2(face.x, face.z)
	label.visibility_range_end = 60.0
	add_child(label)


func _ball(pos: Vector3, scale_to: Vector3, col: Color) -> void:
	_sph_xf.append(Transform3D(Basis().scaled(scale_to), pos))
	_sph_cols.append(col)


func _pine(p: Vector3) -> void:
	_cyl(p + Vector3(0, 0.6, 0), 0.3, 1.2, 1, Color(0.28, 0.18, 0.1))
	var green := Color(0.09, 0.24, 0.12) * randf_range(0.8, 1.3)
	for i in 5:
		var w := 2.4 - i * 0.42
		_cube("solid", p + Vector3(0, 1.3 + i * 0.55, 0), Vector3(w, 0.35, w), green, i * 0.7)
		_cube("solid", p + Vector3(0, 1.5 + i * 0.55, 0), Vector3(w * 0.7, 0.3, w * 0.7), green * 1.15, i * 0.7 + 0.8)
	_body(p + Vector3(0, 1.0, 0), Vector3(0.45, 2.0, 0.45))


func _leafy(p: Vector3, autumn: bool) -> void:
	var bark := Color(0.3, 0.2, 0.12)
	_cyl(p + Vector3(0, 1.3, 0), 0.34, 2.6, 1, bark)
	_cube("solid", p + Vector3(0.3, 2.5, 0), Vector3(0.7, 0.12, 0.12), bark)
	_cube("solid", p + Vector3(-0.25, 2.2, 0.15), Vector3(0.55, 0.1, 0.1), bark, 0.6)
	var leaf := Color(0.62, 0.34, 0.08) if autumn else Color(0.16, 0.36, 0.11)
	for i in 6:
		var off := Vector3(randf_range(-0.9, 0.9), randf_range(2.8, 3.9), randf_range(-0.9, 0.9))
		var r := randf_range(0.6, 1.0)
		_ball(p + off, Vector3(r, r * 0.85, r), leaf * randf_range(0.8, 1.25))
	_body(p + Vector3(0, 1.3, 0), Vector3(0.4, 2.6, 0.4))


func _bollard_cone(p: Vector3) -> void:
	var orange := Color(1.0, 0.42, 0.05)
	_cube("tiny", p + Vector3(0, 0.03, 0), Vector3(0.4, 0.05, 0.4), Color(0.08, 0.08, 0.08))
	_cube("tiny", p + Vector3(0, 0.2, 0), Vector3(0.24, 0.28, 0.24), orange)
	_cube("tiny", p + Vector3(0, 0.4, 0), Vector3(0.18, 0.12, 0.18), Color(0.95, 0.95, 0.95))
	_cube("tiny", p + Vector3(0, 0.54, 0), Vector3(0.11, 0.18, 0.11), orange)


func _smoke(pos: Vector3, dark: float) -> void:
	if _smoke_mesh == null:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.vertex_color_use_as_albedo = true
		_smoke_mesh = SphereMesh.new()
		_smoke_mesh.radius = 0.28
		_smoke_mesh.height = 0.56
		_smoke_mesh.radial_segments = 6
		_smoke_mesh.rings = 3
		_smoke_mesh.material = mat
	var p := CPUParticles3D.new()
	p.mesh = _smoke_mesh
	p.amount = 8 if low else 14
	p.lifetime = 3.5
	p.preprocess = 3.5
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = 0.6
	p.initial_velocity_max = 1.2
	p.gravity = Vector3(0.25, 0.1, 0.0)
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.8
	var fade := Gradient.new()
	fade.set_color(0, Color(dark, dark, dark, 0.45))
	fade.set_color(1, Color(dark + 0.2, dark + 0.2, dark + 0.2, 0.0))
	p.color_ramp = fade
	p.position = pos
	p.visibility_range_end = 70.0
	add_child(p)


# ---------- ориентиры ----------

func _gas_station(o: Vector3, face: Vector3) -> void:
	var concrete := Color(0.34, 0.34, 0.35)
	var red := Color(0.75, 0.1, 0.08)
	var white := Color(0.9, 0.9, 0.88)
	var metal := Color(0.45, 0.47, 0.5)
	_ob(o, face, 0.0, 0.07, 1.0, 18.0, 0.05, 17.0, concrete)
	# навес с подсветкой
	for lx in [-4.2, 4.2]:
		for lz in [1.5, 6.5]:
			_ob(o, face, lx, 2.1, lz, 0.35, 4.2, 0.35, white, true)
	_ob(o, face, 0.0, 4.35, 4.0, 10.5, 0.5, 7.0, white)
	_ob(o, face, 0.0, 4.35, 7.55, 10.6, 0.34, 0.12, red)
	for lx in [-2.6, 2.6]:
		_hbox(o, face, lx, 4.07, 4.0, 1.6, 0.06, 0.6, Color(1.0, 0.95, 0.8), "lamp")
	_text("АЗС «ВОСТОК»", o + face * 7.65 + Vector3(0, 4.35, 0), face, 0.34, white, false)
	# колонки на островках
	for lx in [-2.2, 2.2]:
		_ob(o, face, lx, 0.15, 4.0, 0.9, 0.18, 3.0, Color(0.55, 0.55, 0.5))
		_ob(o, face, lx, 1.0, 4.0, 0.6, 1.55, 0.45, red, true)
		_ob(o, face, lx, 1.45, 4.24, 0.42, 0.35, 0.03, Color(0.08, 0.12, 0.1))
		_ob(o, face, lx, 1.83, 4.0, 0.68, 0.14, 0.52, white)
		_ob(o, face, lx + 0.34, 1.0, 4.0, 0.08, 0.3, 0.14, Color(0.06, 0.06, 0.06))
		_ob(o, face, lx + 0.4, 0.55, 4.2, 0.05, 0.7, 0.05, Color(0.06, 0.06, 0.06))
	# павильон кассы
	_ob(o, face, 0.0, 1.7, -5.0, 9.0, 3.3, 4.5, Color(0.78, 0.74, 0.62), true)
	_ob(o, face, 0.0, 3.45, -5.0, 9.4, 0.25, 4.9, red)
	_hbox(o, face, -2.2, 1.6, -2.72, 3.4, 1.7, 0.06, Color(0.25, 0.4, 0.5), "window")
	_ob(o, face, 1.8, 1.15, -2.72, 1.2, 2.2, 0.08, Color(0.2, 0.13, 0.08))
	for k in 5:
		_ob(o, face, -3.8 + k * 0.8, 1.6, -2.66, 0.05, 1.75, 0.03, metal)
	_text("КАССА • ОПЛАТА ДО ЗАПРАВКИ", o + face * -2.62 + Vector3(0, 2.85, 0), face, 0.24, white)
	# стела с ценами
	_ob(o, face, 7.0, 2.4, 8.0, 0.25, 4.8, 0.25, metal, true)
	_ob(o, face, 7.0, 4.6, 8.0, 2.0, 2.2, 0.3, Color(0.1, 0.12, 0.2))
	_text("92  — —\n95  — —\nДТ  — —", _hp(o, face, 7.0, 4.6, 8.17), face, 0.32, Color(1.0, 0.75, 0.2), false)
	# бочки, шины, баллоны и брошенная машина
	for k in 4:
		var at := _hp(o, face, -7.0 + k * 0.9, 0.55, -2.0 - (k % 2) * 0.7)
		_cyl(at, 0.75, 1.05, 1, Color(0.15, 0.3, 0.5) if k % 2 == 0 else Color(0.6, 0.45, 0.05))
		_cyl(at + Vector3(0, 0.28, 0), 0.8, 0.05, 1, metal)
		_body(at, Vector3(0.7, 1.05, 0.7))
	_tires(_hp(o, face, 6.5, 0.0, -2.5))
	_car(_hp(o, face, 0.0, 0.05, 4.0), absf(face.x) > 0.5, Color(0.55, 0.56, 0.6), true)
	_smoke(_hp(o, face, 0.0, 1.2, 5.6), 0.12)


func _park(o: Vector3, face: Vector3) -> void:
	var path := Color(0.55, 0.5, 0.4)
	var stone := Color(0.6, 0.6, 0.57)
	_ob(o, face, 0.0, 0.07, 0.0, 2.6, 0.05, 21.0, path)
	_ob(o, face, 0.0, 0.072, 0.0, 20.0, 0.05, 2.6, path)
	# фонтан
	var mid := _hp(o, face, 0.0, 0.0, 0.0)
	_cyl(mid + Vector3(0, 0.25, 0), 4.6, 0.5, 1, stone)
	_cyl(mid + Vector3(0, 0.52, 0), 4.0, 0.05, 1, Color(0.1, 0.2, 0.2))
	_cyl(mid + Vector3(0, 0.95, 0), 0.55, 1.4, 1, stone * 0.9)
	_cyl(mid + Vector3(0, 1.6, 0), 1.7, 0.18, 1, stone)
	_cyl(mid + Vector3(0, 2.1, 0), 0.25, 0.9, 1, stone * 0.85)
	_ball(mid + Vector3(0, 2.65, 0), Vector3(0.3, 0.3, 0.3), stone)
	_body(mid + Vector3(0, 0.6, 0), Vector3(3.6, 1.2, 3.6))
	# деревья, скамейки, клумбы
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_leafy(_hp(o, face, 7.5 * sx, 0.0, 7.5 * sz), sz > 0.0)
			_pine(_hp(o, face, 8.5 * sx, 0.0, 3.5 * sz))
			var bed := _hp(o, face, 3.8 * sx, 0.14, 3.8 * sz)
			_cube("solid", bed, Vector3(2.0, 0.24, 2.0), Color(0.22, 0.13, 0.07))
			for i in 16:
				var petals := [Color(0.85, 0.15, 0.2), Color(0.95, 0.8, 0.15), Color(0.7, 0.3, 0.75), Color(0.95, 0.95, 0.95)]
				var at := bed + Vector3(randf_range(-0.85, 0.85), 0.22, randf_range(-0.85, 0.85))
				_cube("tiny", at, Vector3(0.04, 0.24, 0.04), Color(0.2, 0.4, 0.12))
				_cube("tiny", at + Vector3(0, 0.16, 0), Vector3(0.14, 0.08, 0.14), petals[randi() % petals.size()], randf())
		_bench(_hp(o, face, 2.2 * sx, 0.0, 7.0), absf(face.z) > 0.5)
		_bench(_hp(o, face, 2.2 * sx, 0.0, -7.0), absf(face.z) > 0.5)
	# вход в парк: арка с названием
	for sx in [-1.0, 1.0]:
		_ob(o, face, 1.9 * sx, 1.7, 10.6, 0.4, 3.4, 0.4, stone, true)
	_ob(o, face, 0.0, 3.55, 10.6, 4.6, 0.55, 0.35, Color(0.2, 0.28, 0.18))
	_text("ПАРК ПОБЕДЫ", _hp(o, face, 0.0, 3.55, 10.8), face, 0.36, Color(0.95, 0.9, 0.7))


func _checkpoint(o: Vector3, face: Vector3) -> void:
	var olive := Color(0.24, 0.3, 0.16)
	var wood := Color(0.42, 0.3, 0.16)
	var sack := Color(0.55, 0.48, 0.3)
	_ob(o, face, 0.0, 0.07, 0.0, 19.0, 0.05, 19.0, Color(0.3, 0.26, 0.19))
	# вышка с лестницей
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_ob(o, face, -6.5 + 1.1 * sx, 2.2, -5.5 + 1.1 * sz, 0.22, 4.4, 0.22, wood, true)
		_ob(o, face, -6.5 + 1.25 * sx, 5.0, -5.5, 0.1, 0.9, 2.6, wood)
		_ob(o, face, -6.5, 5.0, -5.5 + 1.25 * sx, 2.6, 0.9, 0.1, wood)
	_ob(o, face, -6.5, 4.45, -5.5, 2.8, 0.2, 2.8, wood * 0.8)
	_ob(o, face, -6.5, 6.6, -5.5, 3.2, 0.18, 3.2, olive)
	for k in 11:
		_ob(o, face, -6.5, 0.35 + k * 0.4, -4.2, 0.7, 0.06, 0.06, wood * 0.7)
	_hbox(o, face, -6.5, 6.35, -4.3, 0.35, 0.25, 0.2, Color(1.0, 0.95, 0.8), "lamp")
	# армейский грузовик
	_ob(o, face, 4.5, 1.0, -3.0, 2.5, 0.35, 6.4, olive * 0.7, true)
	_ob(o, face, 4.5, 2.0, -0.8, 2.4, 1.7, 1.7, olive, true)
	_hbox(o, face, 4.5, 2.4, 0.08, 2.0, 0.6, 0.05, Color(0.2, 0.3, 0.35), "window")
	_ob(o, face, 4.5, 2.2, -4.1, 2.45, 1.9, 3.9, Color(0.32, 0.34, 0.2), true)
	for k in 5:
		_ob(o, face, 4.5, 2.2, -5.9 + k * 0.9, 2.52, 1.95, 0.07, olive * 0.8)
	for sx in [-1.0, 1.0]:
		for lz in [-5.2, -3.8, -0.8]:
			var wheel := _hp(o, face, 4.5 + 1.25 * sx, 0.55, lz)
			_cyl(wheel, 1.05, 0.4, 0 if absf(face.z) > 0.5 else 2, Color(0.05, 0.05, 0.05))
			_cyl(wheel, 0.45, 0.44, 0 if absf(face.z) > 0.5 else 2, olive)
		_hbox(o, face, 4.5 + 0.85 * sx, 1.5, 0.12, 0.3, 0.22, 0.06, Color(1.0, 0.95, 0.75), "lamp")
	# палатки, мешки, ящики с патронами
	_tent(_hp(o, face, -5.5, 0.0, 2.0), face)
	_tent(_hp(o, face, 0.0, 0.0, -6.5), face)
	_sandbags(_hp(o, face, -4.5, 0.0, 7.5), face)
	_sandbags(_hp(o, face, 4.5, 0.0, 7.5), face)
	for i in 8:
		var lx := randf_range(-2.0, 2.0)
		var lz := randf_range(-2.0, 2.0)
		_ob(o, face, lx, 0.22, lz, 0.7, 0.34, 0.45, olive * randf_range(0.8, 1.3))
		_ob(o, face, lx, 0.41, lz, 0.72, 0.04, 0.47, sack * 0.6)
	_fire_barrel(_hp(o, face, -1.5, 0.0, 3.5), face)
	_smoke(_hp(o, face, -1.5, 1.4, 3.5), 0.25)
	# флагшток, шлагбаум и предупреждение
	_cyl(_hp(o, face, 7.5, 3.0, 6.0), 0.12, 6.0, 1, Color(0.75, 0.75, 0.78))
	_ob(o, face, 8.3, 5.5, 6.0, 1.5, 0.9, 0.05, Color(0.85, 0.85, 0.85))
	for i in 9:
		_ob(o, face, -2.0 + i * 0.5, 1.05, 9.6, 0.5, 0.14, 0.14, Color(0.85, 0.1, 0.08) if i % 2 == 0 else Color(0.95, 0.95, 0.95))
	_ob(o, face, -2.4, 0.6, 9.6, 0.35, 1.2, 0.35, olive, true)
	_ob(o, face, 0.0, 2.4, 9.3, 3.8, 1.0, 0.1, Color(0.95, 0.75, 0.05))
	for sx in [-1.0, 1.0]:
		_ob(o, face, 1.7 * sx, 1.0, 9.25, 0.1, 2.0, 0.1, Color(0.3, 0.3, 0.3))
	_text("КАРАНТИН\nПРОХОД ЗАПРЕЩЁН", _hp(o, face, 0.0, 2.4, 9.37), face, 0.34, Color(0.05, 0.05, 0.05))


func _playground(o: Vector3, face: Vector3) -> void:
	var blue := Color(0.15, 0.35, 0.7)
	var red := Color(0.75, 0.15, 0.1)
	var yellow := Color(0.95, 0.75, 0.1)
	var metal := Color(0.45, 0.47, 0.5)
	_ob(o, face, 0.0, 0.07, 0.0, 17.0, 0.05, 17.0, Color(0.5, 0.42, 0.28))
	# качели
	for sx in [-1.0, 1.0]:
		_ob(o, face, -4.0 + 2.2 * sx, 1.4, -3.0, 0.16, 2.8, 0.16, blue, true)
	_ob(o, face, -4.0, 2.8, -3.0, 4.6, 0.14, 0.14, blue)
	for k in [-1.0, 1.0]:
		for c in [-0.3, 0.3]:
			_ob(o, face, -4.0 + k + c, 1.75, -3.0, 0.03, 2.0, 0.03, metal)
		_ob(o, face, -4.0 + k, 0.72, -3.0, 0.7, 0.08, 0.3, red)
	# горка
	for sx in [-1.0, 1.0]:
		_ob(o, face, 4.5 + 0.55 * sx, 0.9, -4.5, 0.12, 1.8, 0.12, red, true)
	_ob(o, face, 4.5, 1.8, -4.1, 1.3, 0.12, 1.2, yellow)
	for i in 9:
		_ob(o, face, 4.5, 1.7 - i * 0.19, -3.4 + i * 0.36, 0.8, 0.07, 0.4, Color(0.75, 0.78, 0.82))
	for k in 6:
		_ob(o, face, 4.5, 0.3 + k * 0.28, -4.85, 0.9, 0.05, 0.08, metal)
	# карусель
	var spin := _hp(o, face, 3.5, 0.0, 3.5)
	_cyl(spin + Vector3(0, 0.3, 0), 2.8, 0.12, 1, red)
	_cyl(spin + Vector3(0, 0.75, 0), 0.2, 1.0, 1, metal)
	_cyl(spin + Vector3(0, 1.25, 0), 1.2, 0.07, 1, yellow)
	for i in 6:
		var a := i * TAU / 6.0
		_cyl(spin + Vector3(cos(a) * 1.2, 0.7, sin(a) * 1.2), 0.07, 0.8, 1, blue)
	_body(spin + Vector3(0, 0.3, 0), Vector3(2.0, 0.6, 2.0))
	# песочница с игрушками
	for sx in [-1.0, 1.0]:
		_ob(o, face, -3.5 + 1.4 * sx, 0.2, 3.5, 0.15, 0.25, 2.9, yellow)
		_ob(o, face, -3.5, 0.2, 3.5 + 1.4 * sx, 2.9, 0.25, 0.15, blue)
	_ob(o, face, -3.5, 0.13, 3.5, 2.7, 0.08, 2.7, Color(0.82, 0.7, 0.42))
	_ball(_hp(o, face, -3.0, 0.38, 3.2), Vector3(0.22, 0.22, 0.22), red)
	_ob(o, face, -4.0, 0.3, 4.0, 0.3, 0.26, 0.3, blue)
	_leafy(_hp(o, face, -7.0, 0.0, -7.0), true)
	_leafy(_hp(o, face, 7.0, 0.0, 6.5), true)
	_bench(_hp(o, face, 0.0, 0.0, 6.5), absf(face.x) > 0.5)
	_text("ДЕТСКАЯ ПЛОЩАДКА", _hp(o, face, 0.0, 1.9, 8.55), face, 0.3, yellow)
	_ob(o, face, 0.0, 1.9, 8.48, 3.6, 0.55, 0.08, blue)
	for sx in [-1.0, 1.0]:
		_ob(o, face, 1.6 * sx, 0.9, 8.48, 0.1, 1.8, 0.1, metal)


# ---------- места сюжета ----------

func _fire_barrel(p: Vector3, face: Vector3) -> void:
	super._fire_barrel(p, face)
	fires.append([p + Vector3(0, 1.15, 0), 0.8])


func _hospital_entrance(c: Vector3) -> void:
	var face := Vector3(0, 0, 1)
	var front := c.z + 8.0
	var white := Color(0.9, 0.9, 0.88)
	var red := Color(0.8, 0.08, 0.06)
	var metal := Color(0.5, 0.52, 0.55)
	# козырёк на двух колоннах и вывеска
	for sx in [-1.0, 1.0]:
		_cube("solid", Vector3(c.x + 4.4 * sx, 1.6, front + 2.3), Vector3(0.3, 3.2, 0.3), white)
		_body(Vector3(c.x + 4.4 * sx, 1.6, front + 2.3), Vector3(0.3, 3.2, 0.3))
	_cube("solid", Vector3(c.x, 3.3, front + 1.25), Vector3(9.6, 0.22, 2.6), white)
	_cube("solid", Vector3(c.x, 3.85, front + 2.5), Vector3(9.6, 0.85, 0.14), red)
	_text("ГОРОДСКАЯ БОЛЬНИЦА № 1", Vector3(c.x, 3.85, front + 2.59), face, 0.46, white, false)
	for sx in [-1.0, 1.0]:
		_cube("lamp", Vector3(c.x + 2.6 * sx, 3.16, front + 1.4), Vector3(0.9, 0.08, 0.35), Color(1.0, 0.95, 0.82))
	_pool_xf.append(Transform3D(Basis.IDENTITY, Vector3(c.x, 0.215, front + 3.0)))
	_text("НЕ ОТКРЫВАТЬ\nВНУТРИ МЁРТВЫЕ", Vector3(c.x - 5.6, 1.9, front + 0.09), face, 0.46, red)
	_text("ПРИЁМНЫЙ ПОКОЙ", Vector3(c.x, 2.55, front + 0.14), face, 0.26, Color(0.1, 0.25, 0.45))
	# каталки и накрытые тела
	for i in 2:
		var p := Vector3(c.x - 7.0 - i * 2.2, 0.0, front + 3.0 + i * 0.8)
		_cube("solid", p + Vector3(0, 0.75, 0), Vector3(0.8, 0.08, 2.0), metal, 0.3 * i)
		_cube("solid", p + Vector3(0, 0.86, 0), Vector3(0.72, 0.14, 1.9), white, 0.3 * i)
		_ball(p + Vector3(0.0, 0.98, 0.1), Vector3(0.28, 0.14, 0.75), white * 0.95)
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				_cube("tiny", p + Vector3(0.32 * sx, 0.38, 0.8 * sz), Vector3(0.05, 0.7, 0.05), metal)
		_body(p + Vector3(0, 0.5, 0), Vector3(0.9, 1.0, 2.0))
	for i in 7:
		var p := Vector3(c.x + 6.4 + (i % 4) * 1.15, 0.2, front + 1.4 + (i / 4) * 2.3)
		var bag := Color(0.06, 0.07, 0.09) if i % 3 != 0 else Color(0.55, 0.57, 0.6)
		_ball(p, Vector3(0.34, 0.17, 0.95), bag)
		_cube("tiny", p + Vector3(0, 0.17, 0), Vector3(0.025, 0.012, 1.6), Color(0.3, 0.3, 0.32))
	_van(Vector3(c.x - 10.5, 0.0, front + 6.5), Vector3(1, 0, 0), Color(0.92, 0.92, 0.9), red, "СКОРАЯ")


func _evac_square(c: Vector3) -> void:
	var paint := Color(0.92, 0.92, 0.86)
	var yellow := Color(0.95, 0.72, 0.08)
	var pad := c + Vector3(0, 0, -2.0)
	# посадочный круг с буквой H
	_cyl(pad + Vector3(0, 0.056, 0), 11.0, 0.012, 1, yellow)
	_cyl(pad + Vector3(0, 0.06, 0), 10.2, 0.012, 1, Color(0.17, 0.18, 0.19))
	for sx in [-1.0, 1.0]:
		_cube("solid", pad + Vector3(1.4 * sx, 0.075, 0), Vector3(0.6, 0.012, 4.4), paint)
	_cube("solid", pad + Vector3(0, 0.076, 0), Vector3(2.4, 0.012, 0.6), paint)
	# огни по кругу
	for i in 12:
		var a := TAU * i / 12.0
		var p := pad + Vector3(cos(a) * 5.8, 0.0, sin(a) * 5.8)
		_cube("solid", p + Vector3(0, 0.09, 0), Vector3(0.2, 0.14, 0.2), Color(0.12, 0.12, 0.13))
		_cube("lamp", p + Vector3(0, 0.19, 0), Vector3(0.13, 0.07, 0.13), Color(0.3, 1.0, 0.45) if i % 2 == 0 else Color(1.0, 0.75, 0.2))
	# прожекторы по углам
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var p := c + Vector3(10.0 * sx, 0.0, 9.0 * sz)
			_cube("solid", p + Vector3(0, 2.6, 0), Vector3(0.18, 5.2, 0.18), Color(0.3, 0.32, 0.35))
			_cube("solid", p + Vector3(0, 5.25, 0), Vector3(1.0, 0.45, 0.35), Color(0.16, 0.17, 0.19))
			_cube("lamp", p + Vector3(-0.2 * sx, 5.2, -0.2 * sz), Vector3(0.7, 0.28, 0.12), Color(1.0, 0.97, 0.88))
			_pool_xf.append(Transform3D(Basis.IDENTITY, Vector3(p.x - 2.0 * sx, 0.215, p.z - 2.0 * sz)))
			_body(p + Vector3(0, 1.5, 0), Vector3(0.25, 3.0, 0.25))
	# заграждения сбоку и сзади, ящики и палатки спасателей
	for i in 7:
		for sx in [-1.0, 1.0]:
			var p := c + Vector3(11.2 * sx, 0.6, -7.5 + i * 2.5)
			_cube("solid", p, Vector3(0.12, 0.2, 1.9), Color(0.85, 0.1, 0.08) if i % 2 == 0 else paint)
			_cube("solid", p + Vector3(0, -0.3, 0), Vector3(0.1, 0.55, 0.1), Color(0.3, 0.3, 0.32))
	_tent(c + Vector3(-7.5, 0, 8.5), Vector3(0, 0, -1))
	_tent(c + Vector3(7.5, 0, 8.5), Vector3(0, 0, -1))
	_fire_barrel(c + Vector3(-8.5, 0, -5.0), Vector3(1, 0, 0))
	_fire_barrel(c + Vector3(8.5, 0, -5.0), Vector3(1, 0, 0))
	_cube("solid", c + Vector3(0, 2.3, 10.6), Vector3(6.4, 1.2, 0.14), Color(0.1, 0.35, 0.2))
	for sx in [-1.0, 1.0]:
		_cube("solid", c + Vector3(2.9 * sx, 1.0, 10.66), Vector3(0.14, 2.0, 0.14), Color(0.3, 0.3, 0.32))
	_text("ПУНКТ ЭВАКУАЦИИ", c + Vector3(0, 2.3, 10.52), Vector3(0, 0, -1), 0.55, paint, false)
	_text("ПУНКТ ЭВАКУАЦИИ", c + Vector3(0, 2.3, 10.68), Vector3(0, 0, 1), 0.55, paint, false)


## Разбитые машины, которые всё ещё горят.
func _burning_wrecks() -> void:
	var spots := [[Vector3(-2.9, 0, -24.0), 0.25], [Vector3(31.0, 0, 2.9), PI * 0.5 + 0.3],
			[Vector3(-52.0, 0, -2.8), PI * 0.5 - 0.2], [Vector3(2.8, 0, 58.0), -0.3]]
	for s in spots:
		var p: Vector3 = s[0]
		var yaw: float = s[1]
		_vehicle(VehicleModel.car(VehicleModel.TYPES[0], Color(0.16, 0.1, 0.08), true), p, yaw)
		var size := Vector3(1.9, 1.6, 4.4) if absf(sin(yaw)) < 0.7 else Vector3(4.4, 1.6, 1.9)
		_body(p + Vector3(0, 0.8, 0), size)
		var hood := p + Basis(Vector3.UP, yaw) * Vector3(0, 0, -1.4)
		fires.append([hood + Vector3(0, 1.0, 0), 1.25])
		_smoke(hood + Vector3(0, 2.0, 0), 0.08)


## Следы Кати: объявления о пропаже и красные стрелки «К.» в сторону больницы.
func _story_marks() -> void:
	for spot in [[Vector3(5.34, 1.55, 13.0), Vector3(-1, 0, 0)], [Vector3(-5.34, 1.55, -13.0), Vector3(1, 0, 0)],
			[Vector3(-26.0, 1.55, 5.34), Vector3(0, 0, -1)], [Vector3(52.0, 1.55, -5.34), Vector3(0, 0, 1)],
			[Vector3(5.34, 1.55, 65.0), Vector3(-1, 0, 0)], [Vector3(-65.0, 1.55, 5.34), Vector3(0, 0, -1)]]:
		_poster(spot[0], spot[1])
	var red := Color(0.8, 0.06, 0.04)
	for spot in [[Vector3(-18.0, 0.068, 2.0), PI], [Vector3(-40.0, 0.068, 2.0), PI], [Vector3(-62.0, 0.068, 2.0), PI],
			[Vector3(-78.0, 0.075, 12.0), -PI * 0.5], [Vector3(-78.0, 0.075, 28.0), -PI * 0.5]]:
		var label := Label3D.new()
		label.text = "К. ───►"
		label.font_size = 64
		label.pixel_size = 0.9 / 64.0
		label.modulate = red
		label.outline_size = 0
		label.shaded = true
		label.position = spot[0]
		label.rotation = Vector3(-PI * 0.5, spot[1], 0.0)
		label.visibility_range_end = 70.0
		add_child(label)


## Листовка на фонарном столбе.
func _poster(pos: Vector3, face: Vector3) -> void:
	var size := Vector3(0.03, 0.62, 0.46) if absf(face.x) > 0.5 else Vector3(0.46, 0.62, 0.03)
	_cube("solid", pos, size, Color(0.94, 0.92, 0.82))
	var photo := Vector3(0.01, 0.2, 0.18) if absf(face.x) > 0.5 else Vector3(0.18, 0.2, 0.01)
	_cube("solid", pos + face * 0.022 + Vector3(0, 0.03, 0), photo, Color(0.35, 0.28, 0.25))
	_text("ПРОПАЛА", pos + face * 0.032 + Vector3(0, 0.22, 0), face, 0.085, Color(0.75, 0.05, 0.03))
	_text("Катя Соколова\nмедсестра", pos + face * 0.032 + Vector3(0, -0.19, 0), face, 0.052, Color(0.08, 0.08, 0.08))


# ---------- улицы ----------

func _street_surface() -> void:
	var curb := Color(0.7, 0.69, 0.65)
	var seam := Color(0.33, 0.32, 0.3)
	for s in [-1.0, 1.0]:
		for t in [-1.0, 1.0]:
			# бордюры
			_cube("solid", Vector3(102.75 * s, 0.12, 4.05 * t), Vector3(195.5, 0.24, 0.16), curb)
			_cube("solid", Vector3(4.05 * t, 0.12, 102.75 * s), Vector3(0.16, 0.24, 195.5), curb)
			# швы плитки на тротуарах
			for k in 96:
				var d: float = (6.0 + k * 1.5) * s
				_cube("tiny", Vector3(d, 0.205, SIDEWALK_X * t), Vector3(0.04, 0.006, 2.4), seam)
				_cube("tiny", Vector3(SIDEWALK_X * t, 0.205, d), Vector3(2.4, 0.006, 0.04), seam)
	# ливнёвки, заплатки, лужи
	for k in range(-12, 13):
		if absi(k) < 1:
			continue
		for i in 5:
			_cube("tiny", Vector3(3.75, 0.042, k * 11.0 + i * 0.12), Vector3(0.45, 0.012, 0.05), Color(0.02, 0.02, 0.02))
			_cube("tiny", Vector3(k * 11.0 + i * 0.12, 0.042, -3.75), Vector3(0.05, 0.012, 0.45), Color(0.02, 0.02, 0.02))
	for i in 70:
		var along := randf_range(-130.0, 130.0)
		var side := randf_range(-3.3, 3.3)
		var p := Vector3(side, 0.034, along) if i % 2 == 0 else Vector3(along, 0.034, side)
		if i % 3 == 0:
			_cube("tiny", p, Vector3(randf_range(0.8, 2.0), 0.008, randf_range(0.8, 2.0)), Color(0.08, 0.08, 0.09), randf_range(-0.2, 0.2))
		else:
			var size := randf_range(0.5, 1.7)
			p.y = 0.046
			_cyl_xf.append(Transform3D(Basis().scaled(Vector3(size, 0.006, size * randf_range(0.5, 0.9))), p))
			_cyl_cols.append(Color(0.05, 0.07, 0.1))
	# стоп-линии и стрелки у перекрёстка
	var paint := Color(0.9, 0.9, 0.85)
	for s in [-1.0, 1.0]:
		_cube("solid", Vector3(2.0 * s, 0.052, 9.6 * s), Vector3(3.6, 0.01, 0.35), paint)
		_cube("solid", Vector3(9.6 * s, 0.052, -2.0 * s), Vector3(0.35, 0.01, 3.6), paint)
		_cube("solid", Vector3(2.0 * s, 0.052, 14.0 * s), Vector3(0.18, 0.01, 2.2), paint)
		for w in [-1.0, 1.0]:
			_cube("solid", Vector3(2.0 * s + 0.25 * w, 0.052, 14.0 * s - 0.85 * s), Vector3(0.14, 0.01, 0.8), paint, 0.7 * w * s)


func _power_lines() -> void:
	var wire := Color(0.04, 0.04, 0.05)
	for k in range(-14, 14):
		var a := k * 13.0
		if absf(a) < 12.0 or absf(a + 13.0) < 12.0:
			continue
		for i in 4:
			var at := a + 1.625 + i * 3.25
			var y := 5.95 - (0.28 if i == 1 or i == 2 else 0.1)
			for lift in [0.0, -0.35]:
				_cube("solid", Vector3(POLE_X, y + lift, at), Vector3(0.025, 0.025, 3.3), wire)
				_cube("solid", Vector3(at, y + lift, -POLE_X), Vector3(3.3, 0.025, 0.025), wire)
		# вороны на проводах
		if randf() < 0.3:
			var p := Vector3(POLE_X, 6.0, a + randf_range(1.0, 3.0))
			_ball(p, Vector3(0.11, 0.1, 0.18), Color(0.03, 0.03, 0.04))
			_ball(p + Vector3(0, 0.1, -0.14), Vector3(0.07, 0.07, 0.07), Color(0.03, 0.03, 0.04))
			_cube("tiny", p + Vector3(0, 0.09, -0.23), Vector3(0.025, 0.025, 0.08), Color(0.4, 0.35, 0.1))


func _street_trees() -> void:
	var places := [22.0, 41.0, 56.0, 83.0, 103.0, 122.0]
	var n := 0
	for arm in 4:
		var dir := 1.0 if arm % 2 == 0 else -1.0
		for along in places:
			for s in [-1.0, 1.0]:
				n += 1
				if randf() < 0.3:
					continue
				var p := Vector3(7.4 * s, 0.0, along * dir)
				if arm >= 2:
					p = Vector3(along * dir, 0.0, 7.4 * s)
				if n % 3 == 0:
					_pine(p)
				else:
					_leafy(p, n % 3 == 1)


## Брошенный транспорт: автобус, скорая, полиция, конусы и поваленный столб.
func _vehicles() -> void:
	_bus(Vector3(2.3, 0.0, -66.0), Vector3(0, 0, 1), Color(0.85, 0.6, 0.08), "МАРШРУТ 13")
	_bus(Vector3(58.0, 0.0, 2.3), Vector3(1, 0, 0), Color(0.15, 0.4, 0.65), "ЭВАКУАЦИЯ")
	_van(Vector3(-2.4, 0.0, 34.0), Vector3(0, 0, 1), Color(0.92, 0.92, 0.9), Color(0.8, 0.08, 0.05), "СКОРАЯ")
	_van(Vector3(-34.0, 0.0, -2.4), Vector3(1, 0, 0), Color(0.1, 0.14, 0.3), Color(0.95, 0.95, 0.95), "ПОЛИЦИЯ")
	_smoke(Vector3(2.3, 2.6, -70.5), 0.1)
	_smoke(Vector3(-2.4, 2.0, 36.5), 0.3)
	for i in 6:
		_bollard_cone(Vector3(-0.4 - (i % 2) * 0.7, 0.04, 28.0 + i * 1.6))
		_bollard_cone(Vector3(-28.0 - i * 1.6, 0.04, -0.4 - (i % 2) * 0.7))
		_bollard_cone(Vector3(0.6 + (i % 3) * 0.5, 0.04, -55.0 - i * 1.3))
	# поваленный фонарь поперёк тротуара
	_cube("solid", Vector3(-6.4, 0.3, -34.0), Vector3(5.4, 0.18, 0.18), Color(0.22, 0.22, 0.24), 0.35)
	_cube("solid", Vector3(-3.9, 0.3, -34.9), Vector3(0.55, 0.24, 0.5), Color(0.5, 0.48, 0.4), 0.35)


func _bus(p: Vector3, along: Vector3, paint: Color, title: String) -> void:
	var yaw := 0.0 if absf(along.z) > 0.5 else PI * 0.5
	_vehicle(VehicleModel.bus(paint), p, yaw)
	var size := Vector3(2.55, 3.0, 9.7)
	if absf(along.z) < 0.5:
		size = Vector3(9.7, 3.0, 2.55)
	_body(p + Vector3(0, 1.5, 0), size)
	for sx in [-1.0, 1.0]:
		_text(title, _hp(p, along, 1.29 * sx, 1.3, 0.0), _side_of(along) * sx, 0.42, Color(0.08, 0.08, 0.08))


func _van(p: Vector3, along: Vector3, paint: Color, stripe: Color, title: String) -> void:
	var yaw := 0.0 if absf(along.z) > 0.5 else PI * 0.5
	_vehicle(VehicleModel.van(paint, stripe), p, yaw)
	var size := Vector3(2.15, 2.3, 5.0)
	if absf(along.z) < 0.5:
		size = Vector3(5.0, 2.3, 2.15)
	_body(p + Vector3(0, 1.15, 0), size)
	for sx in [-1.0, 1.0]:
		_text(title, _hp(p, along, 1.1 * sx, 1.7, -0.9), _side_of(along) * sx, 0.4, stripe)


func _litter() -> void:
	var leaves := [Color(0.7, 0.4, 0.08), Color(0.55, 0.22, 0.05), Color(0.75, 0.6, 0.1), Color(0.35, 0.3, 0.08)]
	for i in 1100:
		var along := randf_range(-135.0, 135.0)
		var side := randf_range(3.4, 13.5) * (1.0 if randf() < 0.5 else -1.0)
		var y := 0.215 if absf(side) > 4.0 and absf(side) < 6.5 else 0.06
		var p := Vector3(side, y, along) if i % 2 == 0 else Vector3(along, y, side)
		if i % 5 == 0:
			_cube("tiny", p, Vector3(randf_range(0.1, 0.24), 0.006, randf_range(0.12, 0.3)), Color(0.78, 0.76, 0.7), randf() * TAU)
		elif i % 11 == 0:
			_cyl_xf.append(Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5) * Basis().scaled(Vector3(0.09, 0.2, 0.09)), p + Vector3(0, 0.04, 0)))
			_cyl_cols.append(Color(0.2, 0.45, 0.25) if i % 2 == 0 else Color(0.6, 0.6, 0.65))
		else:
			_cube("tiny", p, Vector3(0.13, 0.008, 0.09), leaves[randi() % leaves.size()], randf() * TAU)
	# высокая трава и сорняки во дворах
	for i in 1300:
		var along := randf_range(-135.0, 135.0)
		var side := randf_range(7.0, 14.0) * (1.0 if randf() < 0.5 else -1.0)
		if absf(along) < 8.0:
			continue
		var p := Vector3(side, 0.16, along) if i % 2 == 0 else Vector3(along, 0.16, side)
		var green := Color(0.24, 0.4, 0.13) * randf_range(0.7, 1.35)
		_cube("tiny", p, Vector3(0.035, randf_range(0.18, 0.42), 0.035), green, randf() * TAU)
		_cube("tiny", p + Vector3(0.07, -0.03, 0.04), Vector3(0.03, randf_range(0.14, 0.32), 0.03), green * 1.2, randf() * TAU)


## Силуэты высоток за краем города: горизонт не выглядит пустым.
func _skyline() -> void:
	for side in 4:
		for i in 17:
			var t := -176.0 + i * 22.0 + randf_range(-5.0, 5.0)
			var far := 172.0 + randf_range(-4.0, 18.0)
			var h := randf_range(14.0, 46.0)
			var w := randf_range(11.0, 19.0)
			var col := Color(0.2, 0.22, 0.27) * randf_range(0.8, 1.3)
			var p := Vector3(t, h * 0.5, far)
			if side == 1:
				p = Vector3(t, h * 0.5, -far)
			elif side == 2:
				p = Vector3(far, h * 0.5, t)
			elif side == 3:
				p = Vector3(-far, h * 0.5, t)
			# на концах главных улиц оставляем просвет
			if absf(t) < 12.0:
				continue
			_cube("solid", p, Vector3(w, h, w * 0.8), col)
			_cube("solid", p + Vector3(0, h * 0.5 + 1.0, 0), Vector3(w * 0.4, 2.0, w * 0.4), col * 0.8)
			var inward := -p
			inward.y = 0.0
			inward = Vector3(signf(inward.x), 0, 0) if absf(p.x) > absf(p.z) else Vector3(0, 0, signf(inward.z))
			for k in 6:
				var depth := w * 0.5 if absf(inward.x) > 0.5 else w * 0.4
				var at := p + inward * (depth + 0.05) + _side_of(inward) * randf_range(-w * 0.35, w * 0.35) + Vector3(0, randf_range(-h * 0.4, h * 0.4), 0)
				var pane := Vector3(0.1, 1.2, 1.4) if absf(inward.x) > 0.5 else Vector3(1.4, 1.2, 0.1)
				_cube("window", at, pane, Color(0.3, 0.36, 0.45))


# ---------- детали к базовым объектам ----------

func _building(c: Vector3, size: Vector3, col: Color, floors: int, ground: String) -> void:
	super._building(c, size, col, floors, ground)
	var front := c.z + size.z * 0.5
	var right := c.x + size.x * 0.5
	var left := c.x - size.x * 0.5
	var metal := Color(0.2, 0.2, 0.22)
	# пожарная лестница на боковой стене
	if floors >= 4:
		for f in range(1, floors):
			var y := f * 3.2 + 0.6
			_cube("solid", Vector3(right + 0.55, y, c.z), Vector3(1.1, 0.08, 2.8), metal)
			_cube("solid", Vector3(right + 1.08, y + 0.9, c.z), Vector3(0.05, 0.05, 2.8), metal)
			for k in 3:
				_cube("tiny", Vector3(right + 1.08, y + 0.45, c.z - 1.35 + k * 1.35), Vector3(0.05, 0.9, 0.05), metal)
			for k in 8:
				_cube("tiny", Vector3(right + 0.3 + k * 0.09, y - 0.3 - k * 0.36, c.z + 1.0 - (f % 2) * 2.0), Vector3(0.1, 0.05, 0.6), metal)
	# кондиционеры, трубы и тарелки
	for k in randi_range(2, 5):
		var y := randi_range(1, maxi(1, floors - 1)) * 3.2 + 0.7
		var z := c.z + randf_range(-size.z * 0.4, size.z * 0.4)
		_cube("solid", Vector3(left - 0.25, y, z), Vector3(0.4, 0.55, 0.85), Color(0.78, 0.78, 0.76))
		_cube("tiny", Vector3(left - 0.46, y, z), Vector3(0.03, 0.4, 0.5), Color(0.12, 0.12, 0.13))
	_cube("solid", Vector3(left - 0.1, size.y * 0.5, front - 0.6), Vector3(0.14, size.y, 0.14), Color(0.35, 0.18, 0.1))
	if randf() < 0.5:
		var dish := Vector3(c.x + randf_range(-size.x * 0.3, size.x * 0.3), size.y + 0.9, front - 0.8)
		_ball(dish, Vector3(0.6, 0.6, 0.14), Color(0.82, 0.82, 0.84))
		_cube("tiny", dish + Vector3(0, -0.5, -0.1), Vector3(0.08, 0.9, 0.08), metal)
	# водяной бак на крыше
	if floors >= 5 and randf() < 0.6:
		var tank := Vector3(c.x + size.x * 0.25, size.y + 2.0, c.z - size.z * 0.22)
		_cyl(tank, 2.2, 2.0, 1, Color(0.42, 0.28, 0.18))
		_cyl(tank + Vector3(0, 1.1, 0), 2.35, 0.2, 1, metal)
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				_cube("solid", tank + Vector3(0.7 * sx, -1.45, 0.7 * sz), Vector3(0.12, 1.1, 0.12), metal)
	# граффити на первом этаже
	if ground == "door" and randf() < 0.55:
		var words := ["ОНИ ЗДЕСЬ", "НЕ ВХОДИТЬ", "SOS", "МЫ УШЛИ НА СЕВЕР", "ЗАРАЖЕНО", "ВОДЫ НЕТ", "БЕГИ", "ТИХО!", "ЕСТЬ ВЫЖИВШИЕ?"]
		var paints := [Color(0.85, 0.08, 0.05), Color(0.95, 0.95, 0.9), Color(0.95, 0.75, 0.1)]
		var word: String = words[randi() % words.size()]
		var tint: Color = paints[randi() % paints.size()]
		_text(word, Vector3(c.x - size.x * 0.28, 1.6, front + 0.08), Vector3(0, 0, 1), minf(0.5, size.x * 0.4 / (word.length() * 0.55)), tint)


func _open_house(c: Vector3, face: Vector3, variant: int) -> void:
	super._open_house(c, face, variant)
	var o := c + face * 6.0
	var titles := ["ЖИЛОЙ ДОМ", "ПРОДУКТЫ", "СКЛАД"]
	var title: String = titles[variant % 3]
	_text(title, _hp(o, face, 0.0, 2.85, HOUSE_D * 0.5 + 0.16), face, 0.3, Color(0.03, 0.12, 0.05))
	var side := _side_of(face)
	_text("СПАСАЙСЯ" if variant % 2 == 0 else "ВНУТРИ ЧИСТО", _hp(o, face, HOUSE_W * 0.5 + 0.03, 1.8, 2.5), side, 0.32, Color(0.85, 0.1, 0.06))
	# коврик, мусорное ведро, почтовый ящик и фонарь у двери
	_ob(o, face, 0.0, 0.12, HOUSE_D * 0.5 + 0.55, 1.2, 0.02, 0.7, Color(0.35, 0.16, 0.1))
	_cyl(_hp(o, face, 1.6, 0.4, HOUSE_D * 0.5 + 0.45), 0.5, 0.8, 1, Color(0.3, 0.33, 0.36))
	_ob(o, face, 1.25, 1.5, HOUSE_D * 0.5 + 0.1, 0.4, 0.28, 0.14, Color(0.2, 0.25, 0.45))
	_hbox(o, face, 1.15, 2.35, HOUSE_D * 0.5 + 0.14, 0.18, 0.26, 0.18, Color(1.0, 0.85, 0.5), "lamp")


func _billboard(p: Vector3, face: Vector3) -> void:
	super._billboard(p, face)
	var ads := ["ЭВАКУАЦИЯ\nМОСТ — 5 КМ", "НЕ ПОДХОДИТЕ\nК БОЛЬНЫМ", "ПЕЙТЕ ТОЛЬКО\nКИПЯЧЁНУЮ ВОДУ", "РАДИО 104.2\nМЫ НЕ ОДНИ"]
	var ad: String = ads[randi() % ads.size()]
	_text(ad, _hp(p, face, 0.0, 3.35, 0.14), face, 0.3, Color(0.97, 0.97, 0.9))


func _kiosk(p: Vector3, face: Vector3) -> void:
	super._kiosk(p, face)
	var names := ["ПЕЧАТЬ", "ШАУРМА", "КВАС", "РЕМОНТ"]
	var title: String = names[randi() % names.size()]
	_text(title, _hp(p, face, 0.0, 2.65, 0.48), face, 0.3, Color(0.15, 0.05, 0.02))
