extends RefCounted
## Подробные машины: плавный кузов, стёкла, колёсные арки, диски, фары, ржавчина.
## Каждая машина — один меш. Локальные оси: x — поперёк, y — вверх, z — вперёд.

const MeshKit := preload("res://scripts/meshkit.gd")

const TYPES := ["sedan", "hatch", "suv", "pickup", "taxi", "police"]

const GLASS := Color(0.16, 0.25, 0.33)
const GLASS_HI := Color(0.42, 0.55, 0.66)
const TIRE := Color(0.055, 0.055, 0.06)
const RIM := Color(0.72, 0.73, 0.76)
const DARK := Color(0.07, 0.07, 0.08)
const CHROME := Color(0.8, 0.81, 0.84)
const RUST := Color(0.4, 0.19, 0.07)
const HEAD := Color(1.0, 0.96, 0.8)
const TAIL := Color(0.75, 0.04, 0.03)
const AMBER := Color(1.0, 0.55, 0.05)


static func _mul(c: Color, k: float) -> Color:
	return Color(c.r * k, c.g * k, c.b * k)


## Сечение кузова поперёк оси z: снизу прямое, плечи и крыша скруглены.
static func _section(z: float, wb: float, wt: float, y0: float, y1: float) -> PackedVector3Array:
	var h := y1 - y0
	var out := PackedVector3Array()
	var half := [Vector2(wb * 0.86, y0), Vector2(wb * 0.98, y0 + h * 0.14), Vector2(wb, y0 + h * 0.45), Vector2(wb * 0.995, y0 + h * 0.68), Vector2(wt, y0 + h * 0.86), Vector2(wt * 0.9, y0 + h * 0.97), Vector2(wt * 0.55, y1 + 0.012)]
	for p in half:
		out.append(Vector3(p.x, p.y, z))
	for i in half.size():
		var q: Vector2 = half[half.size() - 1 - i]
		out.append(Vector3(-q.x, q.y, z))
	return out


static func _body_loft(k: MeshKit, stations: Array, col: Color) -> void:
	var sections := []
	var colors := []
	for s in stations:
		sections.append(_section(s[0], s[1], s[2], s[3], s[4]))
		colors.append(col)
	k.skin(sections, colors)


static func _wheel(k: MeshKit, x: float, z: float, r: float, width: float, flat: bool) -> void:
	var side := signf(x)
	var y := r * 0.88 if flat else r
	var c := Vector3(x, y, z)
	var half := Vector3(width * 0.5, 0, 0)
	k.tube(c - half, c - half * 0.6, r * 0.9, r, TIRE, 16)
	k.tube(c - half * 0.6, c + half * 0.6, r, r, TIRE, 16, false)
	k.tube(c + half * 0.6, c + half, r, r * 0.9, TIRE, 16)
	var face := c + half * side
	k.tube(face, face + Vector3(0.014 * side, 0, 0), r * 0.66, r * 0.63, RIM, 16)
	k.tube(face + Vector3(0.012 * side, 0, 0), face + Vector3(0.022 * side, 0, 0), r * 0.5, r * 0.5, DARK, 14)
	for i in 5:
		var a := TAU * float(i) / 5.0
		var dir := Vector3(0, sin(a), cos(a))
		k.tube(face + Vector3(0.03 * side, 0, 0), face + Vector3(0.022 * side, 0, 0) + dir * r * 0.58, r * 0.1, r * 0.075, RIM, 6)
	k.tube(face + Vector3(0.02 * side, 0, 0), face + Vector3(0.055 * side, 0, 0), r * 0.17, r * 0.1, CHROME, 10)


## Тёмная колёсная ниша и крыло-арка над колесом.
static func _arch(k: MeshKit, x: float, z: float, r: float, col: Color) -> void:
	var side := signf(x)
	var c := Vector3(x, r, z)
	k.tube(c - Vector3(0.06 * side, 0, 0), c + Vector3(0.012 * side, 0, 0), r * 1.15, r * 1.15, Color(0.015, 0.015, 0.018), 18)
	var prev := Vector3.ZERO
	for i in 11:
		var a := lerpf(-0.15, PI + 0.15, float(i) / 10.0)
		var p := c + Vector3(0.02 * side, sin(a) * r * 1.19, cos(a) * r * 1.19)
		if i > 0:
			k.tube(prev, p, 0.05, 0.05, col, 6)
		prev = p


## Стеклянная кабина: крыша, стойки, лобовое, заднее и боковые окна.
static func _cabin(k: MeshKit, zf0: float, zf1: float, zr1: float, zr0: float, wb: float, wt: float, y0: float, y1: float, col: Color, broken: bool) -> void:
	var fl := Vector3(-wb, y0, zf0)
	var fr := Vector3(wb, y0, zf0)
	var tfl := Vector3(-wt, y1, zf1)
	var tfr := Vector3(wt, y1, zf1)
	var rl := Vector3(-wb, y0, zr0)
	var rr := Vector3(wb, y0, zr0)
	var trl := Vector3(-wt, y1, zr1)
	var trr := Vector3(wt, y1, zr1)
	k.quad(fl, fr, tfr, tfl, GLASS, Vector3(0, 0.5, 1))
	k.quad(rl, rr, trr, trl, GLASS, Vector3(0, 0.5, -1))
	k.quad(fr, rr, trr, tfr, GLASS, Vector3(1, 0.3, 0))
	if not broken:
		k.quad(fl, rl, trl, tfl, GLASS, Vector3(-1, 0.3, 0))
	else:
		k.quad(fl, rl, trl, tfl, Color(0.02, 0.02, 0.025), Vector3(-1, 0.3, 0))
	# блик на лобовом стекле
	k.quad(fl.lerp(tfl, 0.15).lerp(fr.lerp(tfr, 0.15), 0.12) + Vector3(0, 0.006, 0.006), fl.lerp(tfl, 0.15).lerp(fr.lerp(tfr, 0.15), 0.26) + Vector3(0, 0.006, 0.006), fl.lerp(tfl, 0.85).lerp(fr.lerp(tfr, 0.85), 0.42) + Vector3(0, 0.006, 0.006), fl.lerp(tfl, 0.85).lerp(fr.lerp(tfr, 0.85), 0.3) + Vector3(0, 0.006, 0.006), GLASS_HI, Vector3(0, 0.5, 1))
	# крыша
	var roof := []
	var cols := []
	for s in [[zf1 + 0.05, -0.01], [zf1 - 0.12, 0.05], [(zf1 + zr1) * 0.5, 0.075], [zr1 + 0.12, 0.05], [zr1 - 0.05, -0.01]]:
		roof.append(_section(s[0], wt + 0.03, wt - 0.03, y1 - 0.04, y1 + float(s[1])))
		cols.append(col)
	k.skin(roof, cols)
	# стойки и уплотнители
	for pair in [[fl, tfl], [fr, tfr], [rl, trl], [rr, trr]]:
		k.tube(pair[0], pair[1], 0.045, 0.04, col, 7)
	var zm0 := (zf0 + zr0) * 0.5
	var zm1 := (zf1 + zr1) * 0.5
	for sx in [-1.0, 1.0]:
		k.tube(Vector3(wb * sx, y0, zm0), Vector3(wt * sx, y1, zm1), 0.04, 0.035, DARK, 6)
		k.tube(Vector3(wb * sx, y0, zf0), Vector3(wb * sx, y0, zr0), 0.022, 0.022, DARK, 6)
		k.tube(Vector3(wt * sx, y1, zf1), Vector3(wt * sx, y1, zr1), 0.03, 0.03, col, 6)
	for x in [-0.3, 0.25]:
		k.tube(Vector3(x, y0 + 0.03, zf0 + 0.01), Vector3(x + 0.34, y0 + 0.14, zf0 - 0.08), 0.009, 0.007, DARK, 4)


static func _lights(k: MeshKit, front_z: float, rear_z: float, w: float, y: float, broken: bool) -> void:
	for sx in [-1.0, 1.0]:
		k.box(Vector3(w * 0.68 * sx, y, front_z), Vector3(0.36, 0.15, 0.08), CHROME, 0.03)
		k.box(Vector3(w * 0.68 * sx, y, front_z + 0.035), Vector3(0.29, 0.105, 0.03), DARK if broken and sx > 0.0 else HEAD, 0.012)
		k.box(Vector3(w * 0.93 * sx, y - 0.01, front_z - 0.03), Vector3(0.09, 0.09, 0.06), AMBER, 0.015)
		k.box(Vector3(w * 0.7 * sx, y + 0.02, rear_z), Vector3(0.34, 0.15, 0.07), TAIL, 0.025)
		k.box(Vector3(w * 0.7 * sx, y - 0.075, rear_z - 0.005), Vector3(0.34, 0.035, 0.06), AMBER, 0.01)


static func _grime(k: MeshKit, wrecked: bool, length: float) -> void:
	# дорожная грязь по низу
	for i in 10:
		var sx := -1.0 if i % 2 == 0 else 1.0
		k.paint(Vector3(sx * 0.9, 0.34, randf_range(-length, length)), 0.34, Color(0.22, 0.18, 0.13), 0.55)
	if wrecked:
		for i in 14:
			var p := Vector3(randf_range(-0.95, 0.95), randf_range(0.45, 1.05), randf_range(-length, length))
			k.paint(p, randf_range(0.16, 0.4), RUST, 0.95)
		k.paint(Vector3(randf_range(-0.6, 0.6), 1.0, length * 0.7), 0.55, Color(0.04, 0.035, 0.03), 0.9)


static func car(type_name: String, paint: Color, wrecked: bool) -> ArrayMesh:
	var k := MeshKit.new()
	var suv := type_name == "suv"
	var pickup := type_name == "pickup"
	var hatch := type_name == "hatch"
	var body := paint
	if type_name == "taxi":
		body = Color(0.95, 0.72, 0.04)
	elif type_name == "police":
		body = Color(0.9, 0.91, 0.93)
	var lift := 0.09 if suv or pickup else 0.0
	var y0 := 0.3 + lift
	var belt := 0.96 + lift
	# нижняя часть кузова: нос, капот, двери, багажник
	_body_loft(k, [
		[-2.22, 0.74, 0.62, y0 + 0.14, belt - 0.14],
		[-2.12, 0.87, 0.76, y0 + 0.04, belt - 0.02],
		[-1.55, 0.93, 0.83, y0, belt + 0.03],
		[-0.6, 0.91, 0.83, y0, belt],
		[0.55, 0.91, 0.83, y0, belt],
		[1.2, 0.93, 0.82, y0, belt - 0.02],
		[1.9, 0.9, 0.76, y0 + 0.02, belt - 0.11],
		[2.18, 0.8, 0.64, y0 + 0.1, belt - 0.22],
	], body)
	# рёбра капота
	for sx in [-1.0, 1.0]:
		k.tube(Vector3(0.42 * sx, belt - 0.005, 0.92), Vector3(0.34 * sx, belt - 0.11, 2.05), 0.022, 0.014, _mul(body, 1.12), 6)
	k.box(Vector3(0, belt + 0.005, 0.9), Vector3(1.5, 0.02, 0.09), DARK, 0.006)
	var broken := wrecked
	var top := belt + 0.56 + (0.08 if suv else 0.0)
	if pickup:
		_cabin(k, 0.86, 0.36, -0.36, -0.5, 0.8, 0.68, belt - 0.02, top, body, broken)
		# кузов-платформа с бортами
		for sx in [-1.0, 1.0]:
			k.box(Vector3(0.86 * sx, belt + 0.13, -1.38), Vector3(0.11, 0.3, 1.62), body, 0.035)
			k.box(Vector3(0.86 * sx, belt + 0.29, -1.38), Vector3(0.13, 0.035, 1.66), DARK, 0.01)
		k.box(Vector3(0, belt + 0.13, -2.17), Vector3(1.82, 0.3, 0.1), body, 0.035)
		k.box(Vector3(0, belt + 0.015, -1.38), Vector3(1.66, 0.03, 1.55), Color(0.12, 0.12, 0.13), 0.008)
		for i in 6:
			k.box(Vector3(-0.63 + float(i) * 0.252, belt + 0.035, -1.38), Vector3(0.07, 0.02, 1.5), Color(0.2, 0.2, 0.21), 0.006)
		k.box(Vector3(0.3, belt + 0.19, -1.0), Vector3(0.55, 0.32, 0.45), Color(0.45, 0.32, 0.18), 0.02)
		k.tube(Vector3(-0.55, belt + 0.14, -1.9), Vector3(-0.55, belt + 0.14, -1.2), 0.13, 0.13, Color(0.55, 0.12, 0.08), 12)
	elif suv:
		_cabin(k, 0.92, 0.45, -1.92, -2.12, 0.83, 0.71, belt - 0.02, top, body, broken)
		for sx in [-1.0, 1.0]:
			k.tube(Vector3(0.55 * sx, top + 0.13, 0.2), Vector3(0.55 * sx, top + 0.13, -1.6), 0.028, 0.028, DARK, 8)
			for z in [0.1, -1.5]:
				k.tube(Vector3(0.55 * sx, top + 0.02, z), Vector3(0.55 * sx, top + 0.13, z), 0.022, 0.022, DARK, 6)
		k.box(Vector3(0, top + 0.21, -0.9), Vector3(0.95, 0.14, 0.65), Color(0.3, 0.27, 0.16), 0.05)
		k.tube(Vector3(0, belt - 0.12, -2.36), Vector3(0, belt - 0.12, -2.21), 0.34, 0.34, TIRE, 18)
		k.tube(Vector3(0, belt - 0.12, -2.38), Vector3(0, belt - 0.12, -2.35), 0.17, 0.17, RIM, 12)
	elif hatch:
		_cabin(k, 0.9, 0.3, -1.45, -2.05, 0.82, 0.68, belt - 0.02, top - 0.02, body, broken)
	else:
		_cabin(k, 0.88, 0.28, -0.82, -1.42, 0.82, 0.66, belt - 0.02, top - 0.04, body, broken)
	# двери: швы, ручки, молдинг, пороги
	for sx in [-1.0, 1.0]:
		for z in [0.82, -0.12, -1.02]:
			if pickup and z < -0.5:
				continue
			k.box(Vector3(0.914 * sx, (y0 + belt) * 0.5 + 0.03, z), Vector3(0.012, belt - y0 - 0.12, 0.022), DARK)
		for z in [0.14, -0.78]:
			if pickup and z < -0.5:
				continue
			k.box(Vector3(0.925 * sx, belt - 0.14, z), Vector3(0.035, 0.045, 0.17), CHROME, 0.012)
		k.box(Vector3(0.925 * sx, y0 + 0.26, -0.12), Vector3(0.03, 0.06, 1.85), _mul(body, 0.55), 0.012)
		k.box(Vector3(0.86 * sx, y0 + 0.04, -0.05), Vector3(0.14, 0.11, 1.9), DARK, 0.035)
		# зеркала
		k.tube(Vector3(0.88 * sx, belt + 0.02, 0.76), Vector3(1.02 * sx, belt + 0.1, 0.72), 0.025, 0.02, DARK, 6)
		k.box(Vector3(1.07 * sx, belt + 0.13, 0.71), Vector3(0.15, 0.12, 0.1), body, 0.035)
		k.box(Vector3(1.07 * sx, belt + 0.13, 0.657), Vector3(0.11, 0.085, 0.012), GLASS_HI)
	# бамперы, решётка, номера, выхлоп
	k.box(Vector3(0, y0 + 0.14, 2.19), Vector3(1.76, 0.24, 0.18), DARK, 0.07)
	k.box(Vector3(0, y0 + 0.14, -2.22), Vector3(1.76, 0.24, 0.18), DARK, 0.07)
	k.box(Vector3(0, y0 + 0.19, 2.285), Vector3(1.3, 0.035, 0.02), CHROME, 0.008)
	k.box(Vector3(0, y0 + 0.19, -2.315), Vector3(1.3, 0.035, 0.02), CHROME, 0.008)
	k.box(Vector3(0, belt - 0.3, 2.19), Vector3(0.72, 0.19, 0.05), DARK, 0.015)
	for i in 4:
		k.box(Vector3(0, belt - 0.365 + float(i) * 0.043, 2.222), Vector3(0.66, 0.012, 0.012), CHROME)
	k.ball(Vector3(0, belt - 0.3, 2.235), Vector3(0.045, 0.045, 0.012), CHROME, 10, 6)
	for z in [2.292, -2.322]:
		k.box(Vector3(0, y0 + 0.11, z), Vector3(0.48, 0.11, 0.012), Color(0.93, 0.93, 0.9), 0.003)
		for i in 5:
			k.box(Vector3(-0.15 + float(i) * 0.075, y0 + 0.11, z + signf(z) * 0.008), Vector3(0.035, 0.06, 0.004), DARK)
	k.tube(Vector3(0.55, y0 + 0.01, -2.05), Vector3(0.55, y0 + 0.01, -2.36), 0.045, 0.05, CHROME, 8)
	_lights(k, 2.16, -2.2, 0.82, belt - 0.29, wrecked)
	if type_name == "taxi":
		k.box(Vector3(0, top + 0.14, -0.25), Vector3(0.55, 0.17, 0.22), Color(1.0, 0.85, 0.2), 0.04)
		for sx in [-1.0, 1.0]:
			for i in 14:
				k.box(Vector3(0.921 * sx, belt - 0.27 - 0.06 * float(i % 2), -0.9 + float(i) * 0.12), Vector3(0.012, 0.06, 0.12), DARK)
	elif type_name == "police":
		for sx in [-1.0, 1.0]:
			k.box(Vector3(0.919 * sx, belt - 0.27, -0.12), Vector3(0.016, 0.24, 1.9), Color(0.08, 0.2, 0.62), 0.006)
		k.box(Vector3(0, top + 0.1, -0.25), Vector3(1.05, 0.05, 0.24), DARK, 0.015)
		k.box(Vector3(-0.3, top + 0.17, -0.25), Vector3(0.4, 0.11, 0.2), Color(0.1, 0.3, 1.0), 0.04)
		k.box(Vector3(0.3, top + 0.17, -0.25), Vector3(0.4, 0.11, 0.2), Color(1.0, 0.08, 0.05), 0.04)
	# колёса; у разбитой одно снято, диск лежит на кирпичах
	var wr := 0.37 + lift * 0.7
	for sx in [-1.0, 1.0]:
		for z in [1.42, -1.42]:
			_arch(k, 0.9 * sx, z, wr, _mul(body, 0.8))
			if wrecked and sx < 0.0 and z < 0.0:
				k.box(Vector3(-0.72, 0.12, z), Vector3(0.3, 0.24, 0.24), Color(0.55, 0.26, 0.18), 0.02)
				k.tube(Vector3(-0.92, wr, z), Vector3(-0.8, wr, z), 0.17, 0.17, RUST, 12)
				continue
			_wheel(k, 0.9 * sx, z, wr, 0.25, wrecked and sx > 0.0 and z > 0.0)
	_grime(k, wrecked, 2.1)
	k.mottle(0.07)
	return k.build(MeshKit.material(0.38, 0.15, true))


static func van(paint: Color, stripe: Color) -> ArrayMesh:
	var k := MeshKit.new()
	_body_loft(k, [
		[-2.45, 0.98, 0.9, 0.55, 2.16],
		[-2.3, 1.05, 0.97, 0.45, 2.27],
		[0.55, 1.05, 0.97, 0.45, 2.27],
		[0.95, 1.05, 0.93, 0.45, 2.12],
		[1.55, 1.05, 0.9, 0.45, 1.34],
		[2.25, 1.0, 0.84, 0.47, 1.16],
		[2.48, 0.88, 0.7, 0.58, 0.98],
	], paint)
	k.quad(Vector3(-0.83, 2.1, 1.02), Vector3(0.83, 2.1, 1.02), Vector3(0.87, 1.4, 1.56), Vector3(-0.87, 1.4, 1.56), GLASS, Vector3(0, 0.7, 1))
	k.tube(Vector3(0, 2.11, 1.03), Vector3(0, 1.4, 1.575), 0.025, 0.025, DARK, 6)
	for sx in [-1.0, 1.0]:
		k.quad(Vector3(1.058 * sx, 1.36, 0.3), Vector3(1.052 * sx, 1.36, 1.38), Vector3(1.012 * sx, 1.9, 0.9), Vector3(1.012 * sx, 1.94, 0.3), GLASS, Vector3(sx, 0.1, 0))
		k.box(Vector3(1.055 * sx, 1.14, -0.55), Vector3(0.02, 0.22, 3.5), stripe, 0.006)
		for z in [0.22, -1.0]:
			k.box(Vector3(1.054 * sx, 1.35, z), Vector3(0.012, 1.55, 0.025), DARK)
			k.box(Vector3(1.075 * sx, 1.28, z - 0.14), Vector3(0.03, 0.05, 0.16), CHROME, 0.01)
		k.box(Vector3(1.19 * sx, 1.55, 1.35), Vector3(0.11, 0.3, 0.09), DARK, 0.03)
		k.tube(Vector3(1.02 * sx, 1.4, 1.42), Vector3(1.16, 1.5, 1.36) * Vector3(sx, 1, 1), 0.02, 0.02, DARK, 6)
		for z in [1.6, -1.6]:
			_arch(k, 1.02 * sx, z, 0.43, DARK)
			_wheel(k, 1.02 * sx, z, 0.43, 0.28, false)
	k.box(Vector3(0, 0.6, 2.48), Vector3(2.04, 0.28, 0.16), DARK, 0.06)
	k.box(Vector3(0, 0.6, -2.5), Vector3(2.04, 0.28, 0.16), DARK, 0.06)
	k.box(Vector3(0, 0.86, 2.47), Vector3(0.8, 0.18, 0.05), DARK, 0.015)
	_lights(k, 2.44, -2.46, 0.95, 0.88, false)
	k.box(Vector3(0, 2.33, -0.2), Vector3(1.5, 0.06, 0.42), DARK, 0.02)
	k.box(Vector3(-0.45, 2.42, -0.2), Vector3(0.55, 0.15, 0.34), Color(0.12, 0.35, 1.0), 0.05)
	k.box(Vector3(0.45, 2.42, -0.2), Vector3(0.55, 0.15, 0.34), Color(1.0, 0.1, 0.06), 0.05)
	_grime(k, false, 2.3)
	for i in 5:
		k.paint(Vector3(randf_range(-1.1, 1.1), randf_range(0.8, 1.7), randf_range(-2.4, 2.4)), 0.24, Color(0.3, 0.02, 0.02), 0.8)
	k.mottle(0.06)
	return k.build(MeshKit.material(0.38, 0.15, true))


static func bus(paint: Color) -> ArrayMesh:
	var k := MeshKit.new()
	_body_loft(k, [
		[-4.82, 1.18, 1.08, 0.55, 1.55],
		[-4.65, 1.25, 1.16, 0.48, 1.6],
		[4.65, 1.25, 1.16, 0.48, 1.6],
		[4.82, 1.18, 1.08, 0.55, 1.55],
	], paint)
	_body_loft(k, [
		[-4.8, 1.17, 0.9, 2.56, 2.92],
		[-4.5, 1.26, 1.02, 2.56, 3.06],
		[4.5, 1.26, 1.02, 2.56, 3.06],
		[4.8, 1.17, 0.9, 2.56, 2.92],
	], _mul(paint, 0.92))
	k.box(Vector3(0, 2.08, 0), Vector3(2.28, 1.05, 9.35), Color(0.04, 0.045, 0.055), 0.02)
	for sx in [-1.0, 1.0]:
		for i in 7:
			var z := -3.9 + float(i) * 1.3
			k.box(Vector3(1.165 * sx, 2.1, z), Vector3(0.03, 0.94, 1.1), GLASS, 0.008)
			k.quad(Vector3(1.183 * sx, 1.75, z - 0.35), Vector3(1.183 * sx, 1.75, z - 0.18), Vector3(1.183 * sx, 2.45, z + 0.2), Vector3(1.183 * sx, 2.45, z + 0.03), GLASS_HI, Vector3(sx, 0, 0))
			k.box(Vector3(1.19 * sx, 2.1, z + 0.65), Vector3(0.11, 1.08, 0.14), paint, 0.03)
		k.box(Vector3(1.19 * sx, 2.1, -4.55), Vector3(0.11, 1.08, 0.22), paint, 0.03)
		k.box(Vector3(1.255 * sx, 0.97, 0), Vector3(0.025, 0.12, 9.2), Color(0.92, 0.92, 0.9), 0.006)
		k.box(Vector3(1.255 * sx, 0.68, 0), Vector3(0.025, 0.09, 9.2), DARK, 0.006)
		for z in [-3.0, 3.0]:
			_arch(k, 1.2 * sx, z, 0.52, DARK)
			_wheel(k, 1.18 * sx, z, 0.52, 0.36, false)
		k.tube(Vector3(1.22 * sx, 2.55, 4.7), Vector3(1.5 * sx, 2.3, 4.95), 0.03, 0.025, DARK, 6)
		k.box(Vector3(1.52 * sx, 2.13, 4.95), Vector3(0.14, 0.34, 0.1), DARK, 0.04)
		for x in [0.35, 0.75]:
			k.box(Vector3(x * sx, 0.98, 4.85), Vector3(0.3, 0.2, 0.05), HEAD, 0.02)
		k.box(Vector3(0.9 * sx, 1.05, -4.85), Vector3(0.28, 0.24, 0.05), TAIL, 0.02)
	# двери на правом борту
	for z in [3.9, -0.4]:
		k.box(Vector3(1.262, 1.55, z), Vector3(0.02, 1.95, 0.95), DARK, 0.006)
		for dz in [-0.22, 0.22]:
			k.box(Vector3(1.275, 1.7, z + dz), Vector3(0.012, 1.4, 0.36), GLASS, 0.004)
	k.box(Vector3(0, 2.08, 4.72), Vector3(2.16, 1.0, 0.06), GLASS, 0.015)
	k.box(Vector3(0, 2.08, 4.757), Vector3(0.05, 1.0, 0.012), DARK)
	k.box(Vector3(0, 2.72, 4.82), Vector3(1.5, 0.22, 0.05), Color(1.0, 0.65, 0.1), 0.02)
	k.box(Vector3(0, 0.6, 4.87), Vector3(2.46, 0.3, 0.16), DARK, 0.07)
	k.box(Vector3(0, 0.6, -4.87), Vector3(2.46, 0.3, 0.16), DARK, 0.07)
	for i in 7:
		k.box(Vector3(0, 0.82 + float(i) * 0.06, -4.84), Vector3(1.1, 0.022, 0.02), DARK)
	k.box(Vector3(0, 3.14, -1.5), Vector3(1.5, 0.2, 2.2), _mul(paint, 0.7), 0.07)
	for z in [2.6, 0.4]:
		k.box(Vector3(0, 3.07, z), Vector3(0.9, 0.06, 0.9), DARK, 0.025)
	_grime(k, false, 4.6)
	for i in 12:
		var sx := -1.0 if i % 2 == 0 else 1.0
		k.paint(Vector3(sx * 1.25, randf_range(0.6, 1.4), randf_range(-4.5, 4.5)), randf_range(0.2, 0.4), RUST, 0.8)
	k.mottle(0.06)
	return k.build(MeshKit.material(0.4, 0.15, true))
