extends RefCounted
## Сборщик мешей. Сотни мелких деталей складываются в один меш с цветами вершин:
## модель выглядит подробно, а телефону это стоит один draw call.

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var cols := PackedColorArray()
var idx := PackedInt32Array()

static var _mats := {}
static var detail := 1.0   # меньше 1 — меньше граней и без фасок: для слабых телефонов


static func _seg(n: int, least: int) -> int:
	if detail >= 1.0:
		return n
	return clampi(roundi(n * detail), mini(n, least), n)


## Общий материал для мешей с цветами вершин.
static func material(rough: float = 0.85, metal: float = 0.0, two_sided: bool = false) -> StandardMaterial3D:
	var key := "%s|%s|%s" % [rough, metal, two_sided]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = rough
		m.metallic = metal
		if two_sided:
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats[key] = m
	return _mats[key]


## Светящийся материал (глаза, фары, огоньки).
static func glow_material(color: Color, energy: float) -> StandardMaterial3D:
	var key := "g|%s|%s" % [color, energy]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = energy
		_mats[key] = m
	return _mats[key]


func _v(p: Vector3, n: Vector3, c: Color) -> int:
	verts.append(p)
	norms.append(n)
	cols.append(c)
	return verts.size() - 1


## Треугольник: порядок вершин выбирается сам, чтобы лицо смотрело по нормалям.
## (В Godot лицевая сторона обходится по часовой стрелке.)
func _tri(a: int, b: int, c: int) -> void:
	var pa: Vector3 = verts[a]
	var face: Vector3 = (verts[c] - pa).cross(verts[b] - pa)
	idx.append(a)
	if face.dot(norms[a] + norms[b] + norms[c]) < 0.0:
		idx.append(c)
		idx.append(b)
	else:
		idx.append(b)
		idx.append(c)


func _quadi(a: int, b: int, c: int, d: int) -> void:
	_tri(a, b, c)
	_tri(a, c, d)


## Плоский четырёхугольник, out_dir — куда он смотрит.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, out_dir: Vector3) -> void:
	var n: Vector3 = (b - a).cross(c - a).normalized()
	if n.dot(out_dir) < 0.0:
		n = -n
	_quadi(_v(a, n, col), _v(b, n, col), _v(c, n, col), _v(d, n, col))


func triangle(a: Vector3, b: Vector3, c: Vector3, col: Color, out_dir: Vector3) -> void:
	var n: Vector3 = (b - a).cross(c - a).normalized()
	if n.dot(out_dir) < 0.0:
		n = -n
	_tri(_v(a, n, col), _v(b, n, col), _v(c, n, col))


## Коробка со скошенными краями (bevel): даёт блики на гранях и выглядит мягче куба.
func box(center: Vector3, size: Vector3, col: Color, bevel: float = 0.0, basis: Basis = Basis.IDENTITY) -> void:
	var h: Vector3 = size * 0.5
	# скошенный куб — это 44 треугольника вместо 12
	var b := minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.9) if detail >= 1.0 else 0.0
	var faces := {}
	for axis in 3:
		for side in 2:
			var s := -1.0 if side == 0 else 1.0
			var u: int = (axis + 1) % 3
			var w: int = (axis + 2) % 3
			var normal := Vector3.ZERO
			normal[axis] = s
			var n: Vector3 = basis * normal
			var ids := []
			for corner in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var p := Vector3.ZERO
				p[axis] = s * h[axis]
				p[u] = corner.x * (h[u] - b)
				p[w] = corner.y * (h[w] - b)
				ids.append(_v(center + basis * p, n, col))
			_quadi(ids[0], ids[1], ids[2], ids[3])
			faces[axis * 2 + side] = ids
	if b <= 0.0:
		return
	# скошенные рёбра и углы соединяют соседние грани
	for axis in 3:
		var u: int = (axis + 1) % 3
		var w: int = (axis + 2) % 3
		for su in 2:
			for sw in 2:
				var fu: Array = faces[u * 2 + su]
				var fw: Array = faces[w * 2 + sw]
				# на грани u оси идут (w, axis), на грани w — (axis, u)
				var cu0 := _corner_id(1.0 if sw == 1 else -1.0, -1.0)
				var cu1 := _corner_id(1.0 if sw == 1 else -1.0, 1.0)
				var cw0 := _corner_id(-1.0, 1.0 if su == 1 else -1.0)
				var cw1 := _corner_id(1.0, 1.0 if su == 1 else -1.0)
				_quadi(fu[cu0], fu[cu1], fw[cw1], fw[cw0])
	for sx in 2:
		for sy in 2:
			for sz in 2:
				var fx: Array = faces[0 + sx]
				var fy: Array = faces[2 + sy]
				var fz: Array = faces[4 + sz]
				var dx := 1.0 if sx == 1 else -1.0
				var dy := 1.0 if sy == 1 else -1.0
				var dz := 1.0 if sz == 1 else -1.0
				_tri(fx[_corner_id(dy, dz)], fy[_corner_id(dz, dx)], fz[_corner_id(dx, dy)])


func _corner_id(a: float, b: float) -> int:
	if b < 0.0:
		return 0 if a < 0.0 else 1
	return 3 if a < 0.0 else 2


## Сужающийся цилиндр между двумя точками — кости, конечности, трубы.
func tube(p0: Vector3, p1: Vector3, r0: float, r1: float, col: Color, sides: int = 8, caps: bool = true) -> void:
	var axis: Vector3 = p1 - p0
	var length := axis.length()
	if length < 0.0001:
		return
	var dir: Vector3 = axis / length
	sides = _seg(sides, 5)
	var helper := Vector3.RIGHT if absf(dir.x) < 0.9 else Vector3.UP
	var u: Vector3 = dir.cross(helper).normalized()
	var w: Vector3 = dir.cross(u)
	var slope := (r0 - r1) / length
	var first := verts.size()
	for i in sides:
		var a := TAU * float(i) / float(sides)
		var radial: Vector3 = u * cos(a) + w * sin(a)
		var n: Vector3 = (radial + dir * slope).normalized()
		_v(p0 + radial * r0, n, col)
		_v(p1 + radial * r1, n, col)
	for i in sides:
		var j: int = (i + 1) % sides
		_quadi(first + i * 2, first + j * 2, first + j * 2 + 1, first + i * 2 + 1)
	if not caps:
		return
	for end in 2:
		var c: Vector3 = p0 if end == 0 else p1
		var r := r0 if end == 0 else r1
		if r <= 0.001:
			continue
		var n: Vector3 = -dir if end == 0 else dir
		var center := _v(c, n, col)
		var ring := verts.size()
		for i in sides:
			var a := TAU * float(i) / float(sides)
			_v(c + (u * cos(a) + w * sin(a)) * r, n, col)
		for i in sides:
			_tri(center, ring + i, ring + (i + 1) % sides)


## Эллипсоид.
func ball(center: Vector3, radii: Vector3, col: Color, seg: int = 10, rings: int = 7, basis: Basis = Basis.IDENTITY) -> void:
	seg = _seg(seg, 6)
	rings = _seg(rings, 4)
	var first := verts.size()
	for r in rings + 1:
		var th := PI * float(r) / float(rings)
		for s in seg:
			var ph := TAU * float(s) / float(seg)
			var d := Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph))
			var n := Vector3(d.x / radii.x, d.y / radii.y, d.z / radii.z).normalized()
			_v(center + basis * (d * radii), basis * n, col)
	for r in rings:
		for s in seg:
			var a := first + r * seg + s
			var b := first + r * seg + (s + 1) % seg
			_quadi(a, b, b + seg, a + seg)


## Точки замкнутого сечения: суперэллипс (power 2 — овал, 4 и больше — скруглённый прямоугольник).
func ring(center: Vector3, half_w: float, half_d: float, sides: int, power: float = 2.0) -> PackedVector3Array:
	var out := PackedVector3Array()
	var e := 2.0 / power
	sides = _seg(sides, 8)
	for i in sides:
		var a := TAU * (float(i) + 0.5) / float(sides)
		var c := cos(a)
		var s := sin(a)
		out.append(center + Vector3(signf(c) * pow(absf(c), e) * half_w, 0.0, signf(s) * pow(absf(s), e) * half_d))
	return out


## Оболочка по набору сечений одинаковой длины. Цвет задаётся на каждое сечение.
func skin(sections: Array, colors: Array, cap_start: bool = true, cap_end: bool = true) -> void:
	var count := sections.size()
	var first_ring: PackedVector3Array = sections[0]
	var sides := first_ring.size()
	var centers := []
	for k in count:
		var sec: PackedVector3Array = sections[k]
		var c := Vector3.ZERO
		for p in sec:
			c += p
		centers.append(c / float(sides))
	var first := verts.size()
	for k in count:
		var sec: PackedVector3Array = sections[k]
		var prev: PackedVector3Array = sections[maxi(k - 1, 0)]
		var next: PackedVector3Array = sections[mini(k + 1, count - 1)]
		var col: Color = colors[k]
		for i in sides:
			var t1: Vector3 = sec[(i + 1) % sides] - sec[(i + sides - 1) % sides]
			var t2: Vector3 = next[i] - prev[i]
			var n: Vector3 = t1.cross(t2)
			var outward: Vector3 = sec[i] - centers[k]
			if n.length_squared() < 0.000001:
				n = outward
			if n.dot(outward) < 0.0:
				n = -n
			_v(sec[i], n.normalized(), col)
	for k in count - 1:
		for i in sides:
			var j: int = (i + 1) % sides
			var a := first + k * sides
			var b := first + (k + 1) * sides
			_quadi(a + i, a + j, b + j, b + i)
	for end in 2:
		if (end == 0 and not cap_start) or (end == 1 and not cap_end):
			continue
		var k := 0 if end == 0 else count - 1
		var other := 1 if end == 0 else count - 2
		var n: Vector3 = (centers[k] - centers[other]).normalized()
		var sec: PackedVector3Array = sections[k]
		var col: Color = colors[k]
		var mid := _v(centers[k], n, col)
		var base := verts.size()
		for p in sec:
			_v(p, n, col)
		for i in sides:
			_tri(mid, base + i, base + (i + 1) % sides)


## Пятнами перекрашивает вершины вокруг точки (кровь, грязь, ржавчина).
func paint(center: Vector3, radius: float, col: Color, strength: float = 1.0) -> void:
	for i in verts.size():
		var p: Vector3 = verts[i]
		var d := p.distance_to(center) / radius
		if d < 1.0:
			var k := clampf((1.0 - d) * 2.0 + (_noise(p * 3.1) - 0.5) * 1.2, 0.0, 1.0)
			var c: Color = cols[i]
			cols[i] = c.lerp(col, k * strength)


## Небольшой разброс яркости по вершинам — поверхности не выглядят пластмассовыми.
func mottle(amount: float, from_vertex: int = 0) -> void:
	for i in range(from_vertex, verts.size()):
		var k := 1.0 + (_noise(verts[i]) - 0.5) * amount
		var c: Color = cols[i]
		cols[i] = Color(c.r * k, c.g * k, c.b * k, c.a)


func _noise(p: Vector3) -> float:
	return fposmod(sin(p.x * 91.7 + p.y * 47.3 + p.z * 63.9) * 4375.85, 1.0)


func is_empty() -> bool:
	return verts.is_empty()


func build(mat: Material = null) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, mat if mat != null else material())
	return mesh
