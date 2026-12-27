extends RefCounted
## Модели зомби: для каждого типа и варианта внешности строятся меши частей тела.
## Меши кэшируются, поэтому все зомби одного вида используют одни и те же данные.

const MeshKit := preload("res://scripts/meshkit.gd")
const ZombieLook := preload("res://scripts/zombie_look.gd")

static var cache := {}

# hip — высота таза, thigh — бедро (голень = hip - thigh), leg_x — ширина постановки ног,
# spine/chest — высота живота и груди, sh_x — плечи, upper/fore — плечо и предплечье,
# ww/cw/cd — полуширина талии и груди, полуглубина груди
const DIMS := {
	"normal": {"hip": 0.9, "thigh": 0.44, "leg_x": 0.115, "leg_r": 0.078, "spine": 0.21, "chest": 0.31, "sh_x": 0.245, "upper": 0.31, "fore": 0.29, "arm_r": 0.052, "head_r": 0.13, "neck": 0.055, "ww": 0.155, "cw": 0.2, "cd": 0.125},
	"runner": {"hip": 0.93, "thigh": 0.46, "leg_x": 0.1, "leg_r": 0.06, "spine": 0.2, "chest": 0.3, "sh_x": 0.2, "upper": 0.36, "fore": 0.35, "arm_r": 0.038, "head_r": 0.12, "neck": 0.065, "ww": 0.105, "cw": 0.16, "cd": 0.095},
	"bloater": {"hip": 0.76, "thigh": 0.38, "leg_x": 0.2, "leg_r": 0.135, "spine": 0.25, "chest": 0.34, "sh_x": 0.41, "upper": 0.3, "fore": 0.27, "arm_r": 0.1, "head_r": 0.135, "neck": 0.03, "ww": 0.33, "cw": 0.34, "cd": 0.24},
	"mutant": {"hip": 1.02, "thigh": 0.52, "leg_x": 0.165, "leg_r": 0.105, "spine": 0.29, "chest": 0.43, "sh_x": 0.4, "upper": 0.44, "fore": 0.45, "arm_r": 0.085, "head_r": 0.15, "neck": 0.04, "ww": 0.19, "cw": 0.33, "cd": 0.2},
	"boss": {"hip": 1.02, "thigh": 0.52, "leg_x": 0.17, "leg_r": 0.11, "spine": 0.29, "chest": 0.45, "sh_x": 0.42, "upper": 0.46, "fore": 0.47, "arm_r": 0.09, "head_r": 0.15, "neck": 0.045, "ww": 0.2, "cw": 0.34, "cd": 0.21},
	"soldier": {"hip": 0.93, "thigh": 0.45, "leg_x": 0.125, "leg_r": 0.085, "spine": 0.22, "chest": 0.33, "sh_x": 0.265, "upper": 0.32, "fore": 0.3, "arm_r": 0.06, "head_r": 0.132, "neck": 0.055, "ww": 0.17, "cw": 0.215, "cd": 0.14},
}
const VARIANTS := {"normal": 6, "runner": 2, "bloater": 2, "mutant": 2, "soldier": 2, "boss": 1}

const SKINS := [Color(0.49, 0.56, 0.42), Color(0.58, 0.59, 0.49), Color(0.45, 0.52, 0.47), Color(0.62, 0.56, 0.48), Color(0.52, 0.53, 0.56), Color(0.55, 0.57, 0.4)]
const BLOOD := Color(0.3, 0.015, 0.02)
const FLESH := Color(0.45, 0.07, 0.07)
const BONE := Color(0.82, 0.78, 0.64)
const DARK := Color(0.07, 0.04, 0.04)


static func get_model(kind: String, variant: int) -> Dictionary:
	var key := "%s|%s" % [kind, variant]
	if not cache.has(key):
		cache[key] = _build(kind, variant)
	return cache[key]


static func variant_count(kind: String) -> int:
	return VARIANTS.get(kind, 1)


static func _sh(c: Color, k: float) -> Color:
	return Color(c.r * k, c.g * k, c.b * k)


# ---------- внешность ----------

static func _look(kind: String, v: int) -> Dictionary:
	var look := {
		"skin": SKINS[(v * 2 + kind.length()) % SKINS.size()], "shirt": Color(0.35, 0.3, 0.26), "pants": Color(0.17, 0.21, 0.32),
		"shoes": Color(0.09, 0.07, 0.06), "hair": Color(0.11, 0.08, 0.05), "hair_style": 1, "sleeves": "short",
		"barefoot": false, "torn": v % 2, "ribs": false, "extra": "", "eye": Color(0.95, 0.88, 0.45), "eye_glow": 1.6,
	}
	match kind:
		"normal":
			match v:
				0:  # клетчатая рубашка
					look.merge({"shirt": Color(0.5, 0.14, 0.12), "extra": "plaid", "sleeves": "long"}, true)
				1:  # строитель
					look.merge({"shirt": Color(0.22, 0.25, 0.28), "pants": Color(0.24, 0.2, 0.14), "extra": "worker", "shoes": Color(0.25, 0.16, 0.08), "hair_style": 0}, true)
				2:  # врач
					look.merge({"shirt": Color(0.84, 0.86, 0.85), "pants": Color(0.2, 0.44, 0.48), "extra": "doctor", "sleeves": "long", "hair_style": 2, "hair": Color(0.45, 0.43, 0.42)}, true)
				3:  # офисный работник
					look.merge({"shirt": Color(0.78, 0.8, 0.84), "pants": Color(0.09, 0.09, 0.11), "extra": "office", "sleeves": "long", "shoes": Color(0.04, 0.03, 0.03), "ribs": true}, true)
				4:  # толстовка с капюшоном
					look.merge({"shirt": Color(0.2, 0.27, 0.33), "pants": Color(0.12, 0.13, 0.15), "extra": "hoodie", "sleeves": "long", "shoes": Color(0.55, 0.55, 0.52)}, true)
				_:  # женщина в платье
					look.merge({"shirt": Color(0.36, 0.2, 0.34), "pants": Color(0.36, 0.2, 0.34), "extra": "dress", "hair_style": 3, "hair": Color(0.3, 0.17, 0.07), "barefoot": true, "torn": 1}, true)
		"runner":
			look.merge({"shirt": Color(0.6, 0.62, 0.56), "pants": Color(0.19, 0.2, 0.25), "extra": "bare", "barefoot": true, "torn": 1, "sleeves": "none", "ribs": true, "hair_style": 2 if v == 0 else 0, "eye": Color(1.0, 0.45, 0.08), "eye_glow": 3.0}, true)
		"bloater":
			look.merge({"skin": Color(0.6, 0.63, 0.42) if v == 0 else Color(0.62, 0.55, 0.5), "shirt": Color(0.55, 0.52, 0.42) if v == 0 else Color(0.3, 0.33, 0.42), "pants": Color(0.24, 0.19, 0.14), "hair_style": 0, "torn": 0, "eye": Color(0.75, 0.95, 0.25), "eye_glow": 2.0}, true)
		"mutant":
			look.merge({"skin": Color(0.45, 0.36, 0.5) if v == 0 else Color(0.55, 0.3, 0.28), "shirt": Color(0.45, 0.36, 0.5) if v == 0 else Color(0.55, 0.3, 0.28), "pants": Color(0.13, 0.11, 0.11), "extra": "mutant", "barefoot": true, "torn": 1, "sleeves": "none", "hair_style": 0, "eye": Color(1.0, 0.75, 0.05), "eye_glow": 4.0}, true)
		"boss":  # главврач Северин: мутант в рваном белом халате
			look.merge({"skin": Color(0.52, 0.55, 0.45), "shirt": Color(0.66, 0.67, 0.62), "pants": Color(0.12, 0.13, 0.17), "shoes": Color(0.05, 0.04, 0.04), "extra": "mutant", "boss": true, "torn": 1, "sleeves": "long", "hair_style": 2, "hair": Color(0.72, 0.72, 0.7), "eye": Color(1.0, 0.08, 0.04), "eye_glow": 5.0}, true)
			look["ribs"] = false
		"soldier":
			look.merge({"shirt": Color(0.27, 0.31, 0.2) if v == 0 else Color(0.33, 0.3, 0.22), "pants": Color(0.23, 0.27, 0.17) if v == 0 else Color(0.29, 0.26, 0.19), "shoes": Color(0.06, 0.055, 0.05), "extra": "soldier", "sleeves": "long", "hair_style": 0, "torn": 0, "eye": Color(1.0, 0.16, 0.08), "eye_glow": 3.0}, true)
	return look


# ---------- ноги ----------

static func _hips(d: Dictionary, look: Dictionary) -> ArrayMesh:
	var k := MeshKit.new()
	var pants: Color = look["pants"]
	var ww: float = d["ww"]
	var cd: float = d["cd"]
	k.skin([k.ring(Vector3(0, -0.1, 0), ww * 0.78, cd * 0.72, 16, 2.4), k.ring(Vector3(0, -0.04, 0.005), ww * 1.06, cd * 0.95, 16, 2.6), k.ring(Vector3(0, 0.07, 0), ww * 0.98, cd * 0.86, 16, 2.6)], [_sh(pants, 0.8), pants, pants])
	if look["extra"] != "dress" and look["extra"] != "mutant":
		var belt := Color(0.09, 0.055, 0.03)
		k.skin([k.ring(Vector3(0, 0.035, 0), ww * 1.035, cd * 0.93, 16, 2.6), k.ring(Vector3(0, 0.075, 0), ww * 1.03, cd * 0.92, 16, 2.6)], [belt, belt], false, false)
		k.box(Vector3(0, 0.055, -cd * 0.93), Vector3(0.06, 0.045, 0.02), Color(0.6, 0.55, 0.35), 0.006)
	if look["extra"] == "dress":
		var dr: Color = look["shirt"]
		k.skin([k.ring(Vector3(0, -0.34, 0), ww * 1.6, cd * 1.5, 16), k.ring(Vector3(0, -0.12, 0), ww * 1.25, cd * 1.15, 16), k.ring(Vector3(0, 0.07, 0), ww * 1.02, cd * 0.92, 16)], [_sh(dr, 0.7), dr, dr], false, false)
		for i in 9:
			var a := TAU * float(i) / 9.0
			var p := Vector3(cos(a) * ww * 1.55, -0.34, sin(a) * cd * 1.45)
			k.triangle(p + Vector3(-0.045, 0.01, 0), p + Vector3(0.045, 0.01, 0), p + Vector3(randf_range(-0.03, 0.03), -randf_range(0.05, 0.13), 0), _sh(dr, 0.65), Vector3(cos(a), 0, sin(a)))
	if look["extra"] == "soldier":
		for sx in [-1.0, 1.0]:
			k.box(Vector3(ww * 1.05 * sx, -0.02, 0.02), Vector3(0.05, 0.11, 0.1), Color(0.14, 0.16, 0.11), 0.015)
	if look.has("boss"):
		# полы халата: разорваны спереди и свисают лоскутами
		var coat: Color = look["shirt"]
		k.skin([k.ring(Vector3(0, -0.46, 0.02), ww * 1.55, cd * 1.45, 16), k.ring(Vector3(0, -0.18, 0.01), ww * 1.28, cd * 1.18, 16), k.ring(Vector3(0, 0.08, 0), ww * 1.06, cd * 0.96, 16)], [_sh(coat, 0.62), _sh(coat, 0.85), coat], false, false)
		k.box(Vector3(0, -0.24, -cd * 1.24), Vector3(0.11, 0.46, 0.015), _sh(look["pants"], 0.9), 0.004)
		for i in 11:
			var a := TAU * float(i) / 11.0
			var p := Vector3(cos(a) * ww * 1.52, -0.46, sin(a) * cd * 1.42 + 0.02)
			k.triangle(p + Vector3(-0.06, 0.01, 0), p + Vector3(0.06, 0.01, 0), p + Vector3(randf_range(-0.04, 0.04), -randf_range(0.07, 0.2), 0), _sh(coat, 0.55), Vector3(cos(a), 0, sin(a)))
		k.paint(Vector3(0.12, -0.3, -cd * 1.4), 0.2, BLOOD, 0.95)
		for i in 9:  # грязь и старые пятна, чтобы халат не светился белым
			var p := Vector3(randf_range(-ww * 1.4, ww * 1.4), randf_range(-0.4, 0.05), -cd * 1.2 if i % 3 != 0 else cd * 1.2)
			k.paint(p, randf_range(0.09, 0.19), Color(0.27, 0.23, 0.17), randf_range(0.45, 0.75))
	k.paint(Vector3(randf_range(-0.1, 0.1), 0.0, -cd), 0.12, BLOOD, 0.85)
	k.mottle(0.24)
	return k.build(ZombieLook.material())


static func _thigh(d: Dictionary, look: Dictionary, side: float) -> ArrayMesh:
	var k := MeshKit.new()
	var r: float = d["leg_r"]
	var t: float = d["thigh"]
	var pants: Color = look["pants"]
	if look["extra"] == "dress":
		pants = look["skin"]
		r *= 0.88
	k.tube(Vector3(0, 0.03, 0), Vector3(0, -t * 0.5, -0.006), r * 1.22, r * 1.1, pants, 10)
	k.tube(Vector3(0, -t * 0.5, -0.006), Vector3(0, -t, 0), r * 1.1, r * 0.88, pants, 10, false)
	k.ball(Vector3(0, -t, 0), Vector3(r * 0.92, r * 0.95, r * 0.95), pants, 10, 6)
	if look["extra"] == "soldier":
		k.box(Vector3(r * 1.1 * side, -t * 0.55, 0), Vector3(0.035, 0.14, 0.11), _sh(pants, 0.75), 0.012)
	elif look["extra"] != "dress" and look["extra"] != "mutant":
		k.box(Vector3(r * 0.55 * side, -t * 0.22, -r * 0.98), Vector3(r * 0.9, 0.1, 0.012), _sh(pants, 0.82), 0.004)
	if look["torn"] == 1 and side > 0.0:
		k.paint(Vector3(0, -t * 0.62, -r), r * 1.3, look["skin"], 1.0)
		k.paint(Vector3(0.02, -t * 0.66, -r), r * 0.8, FLESH, 0.9)
	k.paint(Vector3(randf_range(-r, r), -t * randf_range(0.2, 0.8), -r), r * 1.5, BLOOD, 0.8)
	k.mottle(0.26)
	return k.build(ZombieLook.material())


static func _shin(d: Dictionary, look: Dictionary, side: float) -> ArrayMesh:
	var k := MeshKit.new()
	var r: float = d["leg_r"]
	var hip: float = d["hip"]
	var thigh: float = d["thigh"]
	var s := hip - thigh
	var pants: Color = look["pants"]
	var skin: Color = look["skin"]
	var bare: bool = look["extra"] == "dress" or (look["torn"] == 1 and side < 0.0)
	var barefoot: bool = look["barefoot"]
	var cut := s * 0.45 if bare else s - 0.1
	if look["extra"] == "dress":
		cut = 0.02
	k.tube(Vector3(0, 0, 0), Vector3(0, -cut, 0), r * 0.9, r * 0.82, pants if look["extra"] != "dress" else skin, 10, false)
	k.tube(Vector3(0, -cut, 0), Vector3(0, -s + 0.07, 0.004), r * 0.74, r * 0.52, skin, 10, false)
	if bare and look["extra"] != "dress":
		# рваный край штанины
		for i in 8:
			var a := TAU * float(i) / 8.0
			var dir := Vector3(cos(a), 0, sin(a))
			var p := Vector3(0, -cut, 0) + dir * r * 0.83
			var tang := Vector3(-dir.z, 0, dir.x) * r * 0.36
			k.triangle(p - tang, p + tang, p + Vector3(0, -randf_range(0.03, 0.09), 0), _sh(pants, 0.8), dir)
		k.paint(Vector3(0, -s * 0.66, -r * 0.6), r * 1.1, FLESH, 0.9)
		if side < 0.0:
			k.tube(Vector3(-0.01, -s * 0.56, -r * 0.6), Vector3(0.012, -s * 0.76, -r * 0.52), 0.012, 0.01, BONE, 5)
	if barefoot:
		k.box(Vector3(0, -s + 0.035, -0.035), Vector3(r * 1.5, 0.07, 0.2), skin, 0.03)
		for i in 5:
			var tx := (float(i) - 2.0) * r * 0.3
			k.ball(Vector3(tx, -s + 0.022, -0.14 - (0.012 if i == 2 else 0.0)), Vector3(r * 0.15, 0.02, 0.03), _sh(skin, 0.85), 6, 4)
	else:
		var shoe: Color = look["shoes"]
		var boot: bool = look["extra"] == "soldier" or look["extra"] == "worker"
		if boot:
			k.tube(Vector3(0, -s + 0.2, 0), Vector3(0, -s + 0.07, 0), r * 0.86, r * 0.9, shoe, 10)
			for i in 3:
				k.box(Vector3(0, -s + 0.1 + float(i) * 0.033, -r * 0.88), Vector3(r * 0.9, 0.008, 0.01), Color(0.3, 0.27, 0.2))
		k.box(Vector3(0, -s + 0.06, -0.045), Vector3(r * 1.9, 0.085, 0.255), shoe, 0.035)
		k.box(Vector3(0, -s + 0.014, -0.047), Vector3(r * 2.02, 0.028, 0.272), _sh(shoe, 0.45), 0.008)
		if look["extra"] != "office":
			for i in 3:
				k.box(Vector3(0, -s + 0.106, -0.075 + float(i) * 0.028), Vector3(r * 0.9, 0.006, 0.01), Color(0.55, 0.52, 0.45))
	if look["extra"] == "soldier":
		k.box(Vector3(0, -0.02, -r * 0.95), Vector3(r * 1.5, 0.13, 0.05), Color(0.12, 0.14, 0.1), 0.02)
	k.paint(Vector3(0, -s, -0.1), 0.2, Color(0.2, 0.15, 0.1), 0.7)
	k.mottle(0.26)
	return k.build(ZombieLook.material())


# ---------- туловище ----------

static func _belly(d: Dictionary, look: Dictionary, kind: String) -> ArrayMesh:
	var k := MeshKit.new()
	var ww: float = d["ww"]
	var cw: float = d["cw"]
	var cd: float = d["cd"]
	var h: float = d["spine"]
	var shirt: Color = look["shirt"]
	var skin: Color = look["skin"]
	var colors := [_sh(shirt, 0.85), shirt, shirt, shirt]
	k.skin([k.ring(Vector3(0, -0.01, 0), ww * 0.97, cd * 0.82, 18, 2.5), k.ring(Vector3(0, h * 0.3, 0.008), ww * 0.93, cd * 0.79, 18, 2.4), k.ring(Vector3(0, h * 0.68, 0.006), ww * 1.02, cd * 0.86, 18, 2.4), k.ring(Vector3(0, h + 0.04, 0), (ww + cw) * 0.5 * 1.01, cd * 0.94, 18, 2.4)], colors, true, false)
	if kind == "bloater":
		var belly := _sh(skin, 1.06)
		k.ball(Vector3(0, h * 0.42, -cd * 0.42), Vector3(ww * 1.04, h * 1.02, cd * 1.08), belly, 20, 14)
		var first := k.verts.size()
		for i in 14:
			var a := randf_range(-1.1, 1.1)
			var y := randf_range(-0.55, 0.65)
			var p := Vector3(sin(a) * ww * 1.0 * sqrt(1.0 - y * y * 0.7), h * 0.42 + y * h, -cd * 0.42 - cos(a) * cd * 1.05 * sqrt(1.0 - y * y * 0.7))
			var br := randf_range(0.022, 0.05)
			k.ball(p, Vector3(br, br, br * 0.8), Color(0.72, 0.72, 0.28), 8, 5)
			k.ball(p + Vector3(0, 0, -br * 0.7), Vector3(br * 0.35, br * 0.35, br * 0.3), Color(0.9, 0.86, 0.45), 6, 4)
		k.mottle(0.2, first)
		# вены и разрыв
		for i in 5:
			var x0 := randf_range(-ww * 0.6, ww * 0.6)
			k.tube(Vector3(x0, h * 1.2, -cd * 1.22), Vector3(x0 + randf_range(-0.09, 0.09), h * 0.6, -cd * 1.48), 0.008, 0.004, Color(0.3, 0.16, 0.3), 5)
		k.paint(Vector3(0.07, h * 0.15, -cd * 1.45), 0.13, FLESH, 1.0)
		k.paint(Vector3(-0.12, h * 0.9, -cd * 1.4), 0.1, BLOOD, 0.9)
	elif look["extra"] == "bare" or look["extra"] == "mutant":
		for i in 3:
			k.box(Vector3(0, h * (0.28 + 0.25 * float(i)), -cd * 0.82), Vector3(ww * 1.1, 0.012, 0.02), _sh(skin, 0.72), 0.004)
		k.paint(Vector3(ww * 0.4, h * 0.4, -cd), 0.1, FLESH, 1.0)
	else:
		# прореха на животе
		if look["torn"] == 1:
			k.paint(Vector3(-ww * 0.45, h * 0.45, -cd * 0.8), 0.085, skin, 1.0)
			k.paint(Vector3(-ww * 0.45, h * 0.42, -cd * 0.8), 0.052, FLESH, 1.0)
		for i in 7:
			var x := -ww * 0.85 + float(i) * ww * 0.28
			k.triangle(Vector3(x - 0.03, 0.02, -cd * 0.85), Vector3(x + 0.03, 0.02, -cd * 0.85), Vector3(x + randf_range(-0.02, 0.02), -randf_range(0.03, 0.1), -cd * 0.9), _sh(shirt, 0.75), Vector3(0, 0, -1))
	for i in 2:
		k.paint(Vector3(randf_range(-ww, ww), randf_range(0.0, h), -cd * (1.0 if i == 0 else -1.0)), randf_range(0.07, 0.13), BLOOD, 0.85)
	k.mottle(0.2)
	return k.build(ZombieLook.material())


static func _chest(d: Dictionary, look: Dictionary, kind: String) -> ArrayMesh:
	var k := MeshKit.new()
	var ww: float = d["ww"]
	var cw: float = d["cw"]
	var cd: float = d["cd"]
	var h: float = d["chest"]
	var sx_: float = d["sh_x"]
	var ar: float = d["arm_r"]
	var neck: float = d["neck"]
	var shirt: Color = look["shirt"]
	var skin: Color = look["skin"]
	var extra: String = look["extra"]
	k.skin([k.ring(Vector3(0, 0.0, 0), (ww + cw) * 0.5, cd * 0.92, 18, 2.4), k.ring(Vector3(0, h * 0.36, -0.006), cw * 0.98, cd * 1.06, 18, 2.3), k.ring(Vector3(0, h * 0.68, -0.008), cw * 1.1, cd * 1.08, 18, 2.4), k.ring(Vector3(0, h * 0.88, 0.004), sx_ * 0.92, cd * 0.88, 18, 2.6), k.ring(Vector3(0, h * 1.0, 0.012), sx_ * 0.62, cd * 0.68, 18, 2.2), k.ring(Vector3(0, h * 1.07, 0.012), 0.062, 0.062, 18)], [shirt, shirt, shirt, shirt, _sh(shirt, 0.92), _sh(shirt, 0.8)])
	for sx in [-1.0, 1.0]:
		k.ball(Vector3(sx_ * 0.82 * sx, h * 0.83, 0.004), Vector3(ar * 1.75, ar * 1.55, ar * 1.6), skin if look["sleeves"] == "none" else shirt, 12, 8)
		# грудные мышцы и лопатки дают объём
		k.ball(Vector3(cw * 0.45 * sx, h * 0.62, -cd * 0.82), Vector3(cw * 0.5, h * 0.19, cd * 0.34), shirt, 10, 7)
		k.ball(Vector3(cw * 0.45 * sx, h * 0.66, cd * 0.82), Vector3(cw * 0.42, h * 0.22, cd * 0.3), shirt, 10, 7)
	k.tube(Vector3(0, h * 0.98, 0.012), Vector3(0, h + neck + 0.05, -0.006), 0.058 if kind != "bloater" else 0.1, 0.05 if kind != "bloater" else 0.09, skin, 10, false)
	for sx in [-1.0, 1.0]:
		k.tube(Vector3(0.012 * sx, h * 0.99, -0.045), Vector3(0.042 * sx, h + neck + 0.035, -0.012), 0.011, 0.014, _sh(skin, 0.9), 5, false)
	var front := -cd * 1.1
	match extra:
		"plaid":
			var dark := _sh(shirt, 0.45)
			for i in 4:
				var y := h * (0.12 + 0.22 * float(i))
				k.skin([k.ring(Vector3(0, y, -0.007), cw * (0.99 if i < 1 else 1.02) + 0.004, cd * (0.98 if i < 1 else 1.08) + 0.004, 18, 2.35), k.ring(Vector3(0, y + 0.018, -0.007), cw * (0.99 if i < 1 else 1.02) + 0.004, cd * (0.98 if i < 1 else 1.08) + 0.004, 18, 2.35)], [dark, dark], false, false)
			for i in 4:
				k.box(Vector3(-cw * 0.6 + float(i) * cw * 0.4, h * 0.42, front - 0.002), Vector3(0.016, h * 0.72, 0.006), dark)
		"worker":
			var vest := Color(0.93, 0.45, 0.05)
			var stripe := Color(0.85, 0.87, 0.78)
			k.skin([k.ring(Vector3(0, 0.02, -0.004), (ww + cw) * 0.5 + 0.02, cd * 1.04 + 0.01, 18, 2.6), k.ring(Vector3(0, h * 0.4, -0.01), cw * 1.02 + 0.015, cd * 1.16 + 0.01, 18, 2.6), k.ring(Vector3(0, h * 0.8, -0.008), cw * 1.14 + 0.012, cd * 1.14 + 0.01, 18, 2.6)], [vest, vest, vest], false, false)
			for y in [h * 0.22, h * 0.44]:
				k.skin([k.ring(Vector3(0, y, -0.01), cw * 1.03 + 0.022, cd * 1.17 + 0.016, 18, 2.6), k.ring(Vector3(0, y + 0.028, -0.01), cw * 1.04 + 0.022, cd * 1.17 + 0.016, 18, 2.6)], [stripe, stripe], false, false)
			k.box(Vector3(0, h * 0.42, -cd * 1.2 - 0.016), Vector3(0.012, h * 0.76, 0.008), _sh(vest, 0.4))
		"doctor":
			var coat := Color(0.9, 0.91, 0.9)
			k.box(Vector3(0, h * 0.7, front), Vector3(cw * 0.5, h * 0.42, 0.02), Color(0.45, 0.62, 0.66), 0.006)
			for sx in [-1.0, 1.0]:
				k.tube(Vector3(cw * 0.46 * sx, h * 0.98, -cd * 0.66), Vector3(cw * 0.04 * sx, h * 0.45, front - 0.012), 0.022, 0.012, coat, 6)
				k.box(Vector3(cw * 0.55 * sx, h * 0.14, -cd * 1.0 - 0.006), Vector3(0.09, 0.08, 0.012), _sh(coat, 0.85), 0.004)
				k.tube(Vector3(0.055 * sx, h + neck * 0.6, -0.04), Vector3(0.07 * sx, h * 0.62, front - 0.022), 0.008, 0.008, DARK, 6)
			k.tube(Vector3(0.07, h * 0.62, front - 0.022), Vector3(0.02, h * 0.36, front - 0.024), 0.008, 0.008, DARK, 6)
			k.ball(Vector3(0.02, h * 0.34, front - 0.028), Vector3(0.028, 0.028, 0.014), Color(0.6, 0.62, 0.65), 8, 5)
			k.box(Vector3(-cw * 0.55, h * 0.66, front - 0.004), Vector3(0.06, 0.04, 0.008), Color(0.2, 0.35, 0.7), 0.003)
		"office":
			var tie := Color(0.55, 0.04, 0.05)
			k.box(Vector3(0, h * 0.9, front + 0.006), Vector3(0.04, 0.035, 0.022), tie, 0.008)
			k.skin([k.ring(Vector3(0.016, h * 0.12, front - 0.008), 0.038, 0.006, 8, 6.0), k.ring(Vector3(0.002, h * 0.6, front - 0.012), 0.022, 0.007, 8, 6.0), k.ring(Vector3(0, h * 0.88, front - 0.002), 0.014, 0.007, 8, 6.0)], [tie, tie, tie])
			for sx in [-1.0, 1.0]:
				k.triangle(Vector3(0.008 * sx, h * 0.97, -cd * 0.9), Vector3(0.085 * sx, h * 1.02, -cd * 0.62), Vector3(0.06 * sx, h * 0.84, front + 0.004), Color(0.9, 0.91, 0.93), Vector3(0, 0.3, -1))
		"hoodie":
			k.ball(Vector3(0, h * 0.96, cd * 0.72), Vector3(sx_ * 0.56, h * 0.2, cd * 0.52), _sh(shirt, 0.82), 12, 8)
			k.box(Vector3(0, h * 0.16, front + 0.006), Vector3(cw * 1.2, h * 0.24, 0.024), _sh(shirt, 0.85), 0.01)
			for sx in [-1.0, 1.0]:
				k.tube(Vector3(0.035 * sx, h * 0.98, -cd * 0.66), Vector3(0.042 * sx, h * 0.55, front - 0.016), 0.005, 0.005, Color(0.8, 0.8, 0.78), 5)
		"dress":
			k.paint(Vector3(0, h * 1.02, -cd), 0.14, skin, 1.0)
			k.skin([k.ring(Vector3(0, 0.0, 0), (ww + cw) * 0.5 + 0.008, cd * 0.94 + 0.008, 18, 2.4), k.ring(Vector3(0, 0.035, 0), (ww + cw) * 0.5 + 0.01, cd * 0.96 + 0.008, 18, 2.4)], [_sh(shirt, 0.5), _sh(shirt, 0.5)], false, false)
		"soldier":
			var vest := Color(0.13, 0.15, 0.11)
			var gear := Color(0.2, 0.22, 0.15)
			k.skin([k.ring(Vector3(0, 0.01, -0.004), (ww + cw) * 0.5 + 0.022, cd * 1.08 + 0.012, 18, 3.4), k.ring(Vector3(0, h * 0.4, -0.01), cw * 1.02 + 0.02, cd * 1.2 + 0.012, 18, 3.4), k.ring(Vector3(0, h * 0.82, -0.008), cw * 1.02, cd * 1.18 + 0.008, 18, 3.4)], [vest, vest, vest])
			var vf := -cd * 1.2 - 0.025
			for i in 3:
				var x := (float(i) - 1.0) * cw * 0.55
				k.box(Vector3(x, h * 0.24, vf - 0.022), Vector3(cw * 0.46, h * 0.3, 0.055), gear, 0.014)
				k.box(Vector3(x, h * 0.37, vf - 0.048), Vector3(cw * 0.48, 0.028, 0.014), _sh(gear, 0.7), 0.004)
			k.box(Vector3(-cw * 0.5, h * 0.66, vf - 0.01), Vector3(0.075, 0.1, 0.035), Color(0.09, 0.09, 0.09), 0.01)
			k.tube(Vector3(-cw * 0.5 - 0.02, h * 0.7, vf), Vector3(-cw * 0.5 - 0.02, h * 1.12, -cd * 0.7), 0.006, 0.004, DARK, 5)
			k.box(Vector3(cw * 0.45, h * 0.64, vf - 0.008), Vector3(0.11, 0.05, 0.014), Color(0.45, 0.42, 0.28), 0.003)
			for sx in [-1.0, 1.0]:
				k.box(Vector3(sx_ * 0.5 * sx, h * 1.0, 0.0), Vector3(0.065, 0.03, cd * 1.7), _sh(vest, 1.25), 0.01)
			k.box(Vector3(0, h * 0.45, cd * 1.22 + 0.055), Vector3(cw * 1.3, h * 0.7, 0.1), gear, 0.035)
	if look["ribs"] and kind != "bloater":
		var at := Vector3(-cw * 0.5, h * 0.36, front - 0.004)
		k.paint(at, cw * 0.62, FLESH, 1.0)
		for i in 3:
			var y := h * (0.24 + 0.13 * float(i))
			k.tube(Vector3(-cw * 0.86, y - 0.02, -cd * 0.74), Vector3(-cw * 0.56, y, -cd * 1.16), 0.011, 0.012, BONE, 6)
			k.tube(Vector3(-cw * 0.56, y, -cd * 1.16), Vector3(-cw * 0.14, y + 0.012, -cd * 1.08), 0.012, 0.008, BONE, 6)
	if extra == "mutant":
		# шипы вдоль хребта, рёбра наружу, наросты
		for i in 6:
			var y := h * (0.12 + 0.17 * float(i))
			var sx := -0.07 if i % 2 == 0 else 0.07
			var base := Vector3(sx, y, cd * 0.92)
			k.tube(base, base + Vector3(sx * 0.6, 0.12, 0.17), 0.045, 0.0, BONE, 7)
		for i in (0 if look.has("boss") else 4):
			var y := h * (0.2 + 0.14 * float(i))
			k.tube(Vector3(-cw * 0.95, y - 0.03, -cd * 0.4), Vector3(-cw * 0.55, y, -cd * 1.15), 0.018, 0.02, BONE, 6)
			k.tube(Vector3(-cw * 0.55, y, -cd * 1.15), Vector3(-cw * 0.08, y + 0.02, -cd * 1.14), 0.02, 0.01, BONE, 6)
		var growth := Color(0.45, 0.13, 0.15) if look.has("boss") else Color(0.68, 0.24, 0.36)
		for i in 9:
			var p := Vector3(sx_ * 0.82 + randf_range(-0.09, 0.09), h * 0.9 + randf_range(-0.08, 0.14), randf_range(-0.1, 0.1))
			var tr := randf_range(0.04, 0.09)
			k.ball(p, Vector3(tr, tr, tr), growth, 9, 6)
		for i in (0 if look.has("boss") else 6):
			var x := randf_range(-cw * 0.4, cw * 0.9)
			k.tube(Vector3(x, h * randf_range(0.1, 0.4), -cd * 1.08), Vector3(x + randf_range(-0.1, 0.1), h * randf_range(0.55, 0.9), -cd * 1.14), 0.009, 0.005, Color(0.24, 0.07, 0.3), 5)
	if look.has("boss"):
		# отвороты халата, бейдж и стетоскоп
		for sx in [-1.0, 1.0]:
			k.tube(Vector3(0.05 * sx, h * 1.02, -cd * 0.8), Vector3(0.15 * sx, h * 0.5, -cd * 1.2), 0.022, 0.012, _sh(shirt, 0.7), 6)
			k.tube(Vector3(0.07 * sx, h * 1.04, -cd * 0.78), Vector3(0.09 * sx, h * 0.3, -cd * 1.22), 0.011, 0.011, Color(0.09, 0.09, 0.11), 6)
		k.tube(Vector3(-0.09, h * 0.3, -cd * 1.22), Vector3(0.09, h * 0.3, -cd * 1.22), 0.011, 0.011, Color(0.09, 0.09, 0.11), 6)
		k.ball(Vector3(0, h * 0.24, -cd * 1.24), Vector3(0.035, 0.035, 0.018), Color(0.7, 0.72, 0.76))
		k.box(Vector3(cw * 0.6, h * 0.62, -cd * 1.2), Vector3(0.11, 0.075, 0.012), Color(0.92, 0.92, 0.95), 0.004)
		k.box(Vector3(cw * 0.6, h * 0.645, -cd * 1.213), Vector3(0.09, 0.02, 0.004), Color(0.15, 0.3, 0.7))
	k.paint(Vector3(randf_range(-0.05, 0.05), h * 0.95, -cd), 0.15, BLOOD, 0.95)
	for i in 3:
		k.paint(Vector3(randf_range(-cw, cw), randf_range(0.0, h), -cd * (1.2 if i < 2 else -1.2)), randf_range(0.07, 0.15), BLOOD, 0.85)
	k.mottle(0.2)
	return k.build(ZombieLook.material())


# ---------- голова ----------

static func _head(d: Dictionary, look: Dictionary, kind: String) -> ArrayMesh:
	var k := MeshKit.new()
	var r: float = d["head_r"]
	var skin: Color = look["skin"]
	var hair: Color = look["hair"]
	var style: int = look["hair_style"]
	var extra: String = look["extra"]
	k.ball(Vector3(0, r * 1.1, 0.006), Vector3(r * 0.86, r * 0.98, r * 0.94), skin, 18, 14)
	k.box(Vector3(0, r * 0.66, -r * 0.4), Vector3(r * 1.18, r * 0.56, r * 0.86), skin, r * 0.22)
	k.box(Vector3(0, r * 1.22, -r * 0.8), Vector3(r * 1.3, r * 0.2, r * 0.24), _sh(skin, 0.88), r * 0.09)
	for sx in [-1.0, 1.0]:
		k.ball(Vector3(r * 0.36 * sx, r * 1.03, -r * 0.83), Vector3(r * 0.25, r * 0.17, r * 0.1), DARK, 10, 6)
		k.ball(Vector3(r * 0.5 * sx, r * 0.78, -r * 0.7), Vector3(r * 0.2, r * 0.14, r * 0.17), skin, 8, 6)
		k.ball(Vector3(r * 0.87 * sx, r * 1.0, r * 0.04), Vector3(r * 0.09, r * 0.22, r * 0.15), _sh(skin, 0.85), 8, 6)
		k.ball(Vector3(r * 0.91 * sx, r * 1.0, r * 0.02), Vector3(r * 0.04, r * 0.11, r * 0.07), _sh(skin, 0.55), 6, 4)
	# нос
	k.tube(Vector3(0, r * 1.07, -r * 0.9), Vector3(0, r * 0.76, -r * 1.08), r * 0.08, r * 0.15, _sh(skin, 0.92), 7)
	for sx in [-1.0, 1.0]:
		k.ball(Vector3(r * 0.075 * sx, r * 0.72, -r * 1.07), Vector3(r * 0.04, r * 0.03, r * 0.04), DARK, 5, 4)
	# пасть и верхние зубы
	k.box(Vector3(0, r * 0.4, -r * 0.5), Vector3(r * 0.86, r * 0.14, r * 0.6), Color(0.16, 0.02, 0.02), r * 0.04)
	var tooth := Color(0.8, 0.74, 0.55)
	for i in 7:
		if i == 2 and look["torn"] == 1:
			continue
		var tx := (float(i) - 3.0) * r * 0.115
		var tz := -r * 0.86 + absf(float(i) - 3.0) * r * 0.035
		k.box(Vector3(tx, r * 0.42, tz), Vector3(r * 0.085, r * (0.15 + 0.05 * float(i % 2)), r * 0.05), tooth, r * 0.012)
	# рана на голове
	var wx := -r * 0.55 if look["torn"] == 1 else r * 0.55
	k.paint(Vector3(wx, r * 1.55, -r * 0.6), r * 0.5, FLESH, 1.0)
	k.paint(Vector3(-wx * 0.6, r * 0.75, -r * 0.8), r * 0.3, BLOOD, 0.8)
	if style == 1:
		k.ball(Vector3(0, r * 1.33, r * 0.17), Vector3(r * 0.9, r * 0.81, r * 0.86), hair, 16, 12)
	elif style == 2:
		k.ball(Vector3(0, r * 1.33, r * 0.17), Vector3(r * 0.9, r * 0.8, r * 0.85), hair, 16, 12)
		for i in 22:
			var a := randf_range(-PI, PI)
			var el := randf_range(0.35, 1.45)
			var dir := Vector3(sin(a) * cos(el), sin(el), absf(cos(a)) * cos(el))
			var base := Vector3(0, r * 1.33, r * 0.17) + dir * r * 0.82
			k.tube(base, base + dir * r * randf_range(0.2, 0.5) + Vector3(0, -r * 0.12, 0), r * 0.09, 0.0, _sh(hair, randf_range(0.8, 1.3)), 5)
	elif style == 3:
		k.ball(Vector3(0, r * 1.32, r * 0.17), Vector3(r * 0.96, r * 0.85, r * 0.9), hair, 16, 12)
		for i in 26:
			var a := -0.45 + float(i) / 25.0 * (PI + 0.9)
			var p := Vector3(cos(a) * r * 0.9, r * 1.35, maxf(sin(a), 0.0) * r * 0.95 + r * 0.02)
			var low := Vector3(p.x * randf_range(1.05, 1.3), r * randf_range(-0.55, 0.05), p.z + randf_range(0.0, 0.05))
			k.tube(p, low, r * 0.17, r * 0.02, _sh(hair, randf_range(0.75, 1.25)), 5, false)
	match extra:
		"worker":
			var helm := Color(0.96, 0.76, 0.06)
			k.ball(Vector3(0, r * 1.55, 0.01), Vector3(r * 1.02, r * 0.7, r * 1.08), helm, 18, 12)
			k.skin([k.ring(Vector3(0, r * 1.46, -r * 0.1), r * 1.16, r * 1.3, 20), k.ring(Vector3(0, r * 1.54, -r * 0.06), r * 1.08, r * 1.2, 20)], [_sh(helm, 0.85), helm])
			k.box(Vector3(0, r * 2.2, 0.01), Vector3(r * 0.2, r * 0.14, r * 1.5), _sh(helm, 1.05), r * 0.06)
		"doctor":
			k.box(Vector3(0, r * 0.05, -r * 0.55), Vector3(r * 1.0, r * 0.45, r * 0.16), Color(0.55, 0.74, 0.82), r * 0.06)
			for sx in [-1.0, 1.0]:
				k.tube(Vector3(r * 0.48 * sx, r * 0.18, -r * 0.55), Vector3(r * 0.86 * sx, r * 1.05, r * 0.05), r * 0.02, r * 0.02, Color(0.8, 0.86, 0.9), 4)
		"office":
			for sx in [-1.0, 1.0]:
				k.box(Vector3(r * 0.36 * sx, r * 1.19, -r * 0.98), Vector3(r * 0.52, r * 0.05, r * 0.05), DARK)
				k.box(Vector3(r * 0.36 * sx, r * 0.87, -r * 0.98), Vector3(r * 0.52, r * 0.05, r * 0.05), DARK)
				for ox in [-0.25, 0.25]:
					k.box(Vector3(r * (0.36 + ox) * sx, r * 1.03, -r * 0.98), Vector3(r * 0.05, r * 0.36, r * 0.05), DARK)
				k.tube(Vector3(r * 0.62 * sx, r * 1.12, -r * 0.98), Vector3(r * 0.92 * sx, r * 1.05, 0.0), r * 0.025, r * 0.025, DARK, 4)
			k.box(Vector3(0, r * 1.08, -r * 1.0), Vector3(r * 0.22, r * 0.04, r * 0.04), DARK)
		"hoodie":
			var hood := Color(0.2, 0.27, 0.33)
			k.ball(Vector3(0, r * 1.3, r * 0.3), Vector3(r * 1.08, r * 1.02, r * 0.94), hood, 18, 12)
			for sx in [-1.0, 1.0]:
				k.tube(Vector3(r * 0.92 * sx, r * 1.3, -r * 0.28), Vector3(r * 0.5 * sx, r * 0.1, -r * 0.34), r * 0.14, r * 0.1, _sh(hood, 0.85), 7)
				k.tube(Vector3(r * 0.92 * sx, r * 1.3, -r * 0.28), Vector3(r * 0.34 * sx, r * 2.08, -r * 0.28), r * 0.14, r * 0.13, _sh(hood, 0.85), 7)
			k.tube(Vector3(-r * 0.34, r * 2.08, -r * 0.28), Vector3(r * 0.34, r * 2.08, -r * 0.28), r * 0.13, r * 0.13, _sh(hood, 0.85), 7)
		"soldier":
			var helm := Color(0.24, 0.29, 0.18)
			k.ball(Vector3(0, r * 1.55, 0.012), Vector3(r * 1.08, r * 0.76, r * 1.14), helm, 18, 12)
			k.skin([k.ring(Vector3(0, r * 1.34, 0.01), r * 1.1, r * 1.18, 20), k.ring(Vector3(0, r * 1.54, 0.012), r * 1.09, r * 1.16, 20)], [_sh(helm, 0.75), helm], false, false)
			k.box(Vector3(0, r * 1.8, -r * 1.02), Vector3(r * 0.5, r * 0.3, r * 0.26), Color(0.07, 0.07, 0.08), r * 0.06)
			for sx in [-1.0, 1.0]:
				k.tube(Vector3(r * 0.2 * sx, r * 1.8, -r * 1.1), Vector3(r * 0.22 * sx, r * 1.72, -r * 1.42), r * 0.13, r * 0.15, Color(0.05, 0.05, 0.06), 9)
				k.tube(Vector3(r * 0.92 * sx, r * 1.34, 0.0), Vector3(r * 0.42 * sx, r * 0.24, -r * 0.6), r * 0.05, r * 0.05, Color(0.1, 0.11, 0.08), 4)
			k.box(Vector3(0, r * 0.52, -r * 0.86), Vector3(r * 0.9, r * 0.52, r * 0.3), Color(0.08, 0.09, 0.08), r * 0.11)
			for sx in [-1.0, 1.0]:
				k.tube(Vector3(r * 0.34 * sx, r * 0.42, -r * 0.95), Vector3(r * 0.5 * sx, r * 0.36, -r * 1.14), r * 0.17, r * 0.2, Color(0.13, 0.15, 0.11), 9)
		"mutant" when not look.has("boss"):
			for sx in [-1.0, 1.0]:
				k.tube(Vector3(r * 0.5 * sx, r * 1.8, -r * 0.3), Vector3(r * 0.95 * sx, r * 2.45, -r * 0.1), r * 0.19, 0.0, BONE, 8)
			k.ball(Vector3(-r * 0.5, r * 1.45, -r * 0.72), Vector3(r * 0.2, r * 0.18, r * 0.14), DARK, 8, 6)
			k.ball(Vector3(r * 0.55, r * 1.5, r * 0.3), Vector3(r * 0.5, r * 0.45, r * 0.5), Color(0.66, 0.26, 0.36), 10, 7)
	if look.has("boss"):
		# треснувшие очки и налобный рефлектор
		var frame := Color(0.08, 0.07, 0.07)
		for sx in [-1.0, 1.0]:
			var c := Vector3(r * 0.36 * sx, r * 1.02, -r * 1.04)
			for i in 10:
				var a0 := TAU * float(i) / 10.0
				var a1 := TAU * float(i + 1) / 10.0
				k.tube(c + Vector3(cos(a0), sin(a0), 0) * r * 0.22, c + Vector3(cos(a1), sin(a1), 0) * r * 0.22, r * 0.028, r * 0.028, frame, 4)
		k.tube(Vector3(-r * 0.15, r * 1.05, -r * 1.06), Vector3(r * 0.15, r * 1.05, -r * 1.06), r * 0.028, r * 0.028, frame, 4)
		k.ball(Vector3(0, r * 1.68, -r * 0.82), Vector3(r * 0.26, r * 0.26, r * 0.08), Color(0.82, 0.85, 0.9), 12, 8)
	if kind == "bloater":
		k.ball(Vector3(0, r * 0.42, -r * 0.2), Vector3(r * 1.12, r * 0.5, r * 0.9), skin, 14, 9)
		for i in 5:
			var p := Vector3(randf_range(-0.7, 0.7) * r, randf_range(0.6, 1.8) * r, -r * 0.88)
			k.ball(p, Vector3(r * 0.11, r * 0.11, r * 0.1), Color(0.74, 0.72, 0.3), 6, 4)
	k.mottle(0.2)
	return k.build(ZombieLook.material())


static func _eyes(d: Dictionary, look: Dictionary, mutant: bool) -> ArrayMesh:
	var k := MeshKit.new()
	var r: float = d["head_r"]
	var white := Color(1, 1, 1)
	for sx in [-1.0, 1.0]:
		k.ball(Vector3(r * 0.36 * sx, r * 1.02, -r * 0.92), Vector3(r * 0.11, r * 0.085, r * 0.06), white, 8, 6)
	if mutant:
		k.ball(Vector3(-r * 0.5, r * 1.45, -r * 0.84), Vector3(r * 0.09, r * 0.08, r * 0.05), white, 8, 6)
	var col: Color = look["eye"]
	var glow: float = look["eye_glow"]
	return k.build(MeshKit.glow_material(col, glow))


static func _jaw(d: Dictionary, look: Dictionary) -> ArrayMesh:
	var k := MeshKit.new()
	var r: float = d["head_r"]
	var skin: Color = look["skin"]
	k.box(Vector3(0, -r * 0.2, -r * 0.34), Vector3(r * 1.02, r * 0.22, r * 0.86), _sh(skin, 0.94), r * 0.1)
	k.ball(Vector3(0, -r * 0.2, -r * 0.7), Vector3(r * 0.28, r * 0.18, r * 0.16), skin, 8, 6)
	for sx in [-1.0, 1.0]:
		k.tube(Vector3(r * 0.45 * sx, -r * 0.18, -r * 0.05), Vector3(r * 0.62 * sx, r * 0.18, r * 0.16), r * 0.11, r * 0.09, skin, 6)
	k.box(Vector3(0, -r * 0.085, -r * 0.38), Vector3(r * 0.74, r * 0.05, r * 0.66), Color(0.25, 0.03, 0.03), r * 0.012)
	var tooth := Color(0.76, 0.7, 0.5)
	for i in 6:
		var tx := (float(i) - 2.5) * r * 0.125
		var tz := -r * 0.72 + absf(float(i) - 2.5) * r * 0.035
		k.box(Vector3(tx, -r * 0.05, tz), Vector3(r * 0.08, r * (0.11 + 0.05 * float(i % 3 == 0)), r * 0.05), tooth, r * 0.01)
	k.paint(Vector3(randf_range(-0.3, 0.3) * r, -r * 0.2, -r * 0.75), r * 0.55, BLOOD, 0.95)
	k.mottle(0.2)
	return k.build(ZombieLook.material())


# ---------- руки ----------

static func _upper_arm(d: Dictionary, look: Dictionary, side: float, thick: float) -> ArrayMesh:
	var k := MeshKit.new()
	var r: float = float(d["arm_r"]) * thick
	var u: float = d["upper"]
	var skin: Color = look["skin"]
	var shirt: Color = look["shirt"]
	var sleeves: String = look["sleeves"]
	var col := skin if sleeves == "none" else shirt
	k.ball(Vector3(0, -0.005, 0), Vector3(r * 1.32, r * 1.38, r * 1.3), col, 10, 7)
	if sleeves == "short":
		k.tube(Vector3(0, 0, 0), Vector3(0, -u * 0.55, 0), r * 1.3, r * 1.16, shirt, 10, false)
		k.tube(Vector3(0, -u * 0.5, 0), Vector3(0, -u, 0), r * 0.98, r * 0.82, skin, 10, false)
	else:
		k.tube(Vector3(0, 0, 0), Vector3(0, -u * 0.45, -0.004), r * 1.26, r * 1.12, col, 10, false)
		k.tube(Vector3(0, -u * 0.45, -0.004), Vector3(0, -u, 0), r * 1.12, r * 0.88, col, 10, false)
	k.ball(Vector3(0, -u, 0), Vector3(r * 0.9, r * 0.92, r * 0.92), col, 9, 6)
	if look["extra"] == "mutant" and (side < 0.0 or not look.has("boss")):
		for i in 3:
			k.tube(Vector3(r * side, -u * (0.2 + 0.28 * float(i)), 0.01), Vector3(r * 2.4 * side, -u * (0.14 + 0.28 * float(i)), 0.05), r * 0.3, 0.0, BONE, 6)
	if look["extra"] == "soldier":
		k.box(Vector3(r * 1.22 * side, -u * 0.3, 0), Vector3(0.016, 0.075, 0.075), Color(0.55, 0.12, 0.1), 0.006)
	k.paint(Vector3(0, -u * randf_range(0.3, 0.9), -r), r * 1.8, BLOOD, 0.75)
	k.mottle(0.24)
	return k.build(ZombieLook.material())


static func _forearm(d: Dictionary, look: Dictionary, side: float, thick: float, claw: float) -> ArrayMesh:
	var k := MeshKit.new()
	var r: float = float(d["arm_r"]) * thick
	var f: float = d["fore"]
	var skin: Color = look["skin"]
	var shirt: Color = look["shirt"]
	var long_sleeve: bool = look["sleeves"] == "long" and not (look["torn"] == 1 and side > 0.0)
	if long_sleeve:
		k.tube(Vector3(0, 0, 0), Vector3(0, -f * 0.82, 0), r * 0.94, r * 0.82, shirt, 10, false)
		k.tube(Vector3(0, -f * 0.78, 0), Vector3(0, -f * 0.86, 0), r * 0.9, r * 0.9, _sh(shirt, 0.7), 10)
		k.tube(Vector3(0, -f * 0.82, 0), Vector3(0, -f, 0), r * 0.64, r * 0.56, skin, 9, false)
	else:
		k.tube(Vector3(0, 0, 0), Vector3(0, -f * 0.35, -0.004), r * 0.9, r * 0.94, skin, 10, false)
		k.tube(Vector3(0, -f * 0.35, -0.004), Vector3(0, -f, 0), r * 0.94, r * 0.54, skin, 10, false)
		k.paint(Vector3(r * 0.6 * side, -f * 0.5, -r * 0.7), r * 1.3, FLESH, 0.95)
	var hand := skin
	if look["extra"] == "soldier" or look["extra"] == "worker":
		hand = Color(0.1, 0.1, 0.09) if look["extra"] == "soldier" else Color(0.55, 0.4, 0.2)
	var hw: float = float(d["arm_r"]) * thick
	k.box(Vector3(0, -f - hw * 0.75, -0.004), Vector3(hw * 1.75, hw * 1.55, hw * 0.85), hand, hw * 0.3)
	for i in 4:
		var x := -hw * 0.64 + float(i) * hw * 0.43
		var ln := hw * (1.0 - absf(float(i) - 1.5) * 0.14)
		var a := Vector3(x, -f - hw * 1.45, -0.004)
		var b := a + Vector3(x * 0.1, -ln * 0.85, -hw * 0.3)
		var c := b + Vector3(0, -ln * 0.45, -hw * 0.65)
		k.tube(a, b, hw * 0.21, hw * 0.17, hand, 6, false)
		k.tube(b, c, hw * 0.17, hw * 0.12, _sh(hand, 0.85), 6)
		if claw > 0.0:
			k.tube(c, c + Vector3(0, -claw * 0.75, -claw * 0.6), hw * 0.13, 0.0, BONE, 6)
		else:
			k.ball(c + Vector3(0, -hw * 0.04, -hw * 0.06), Vector3(hw * 0.11, hw * 0.13, hw * 0.1), DARK, 5, 4)
	var t0 := Vector3(-side * hw * 0.8, -f - hw * 0.5, -0.008)
	var t1 := t0 + Vector3(-side * hw * 0.45, -hw * 0.6, -hw * 0.4)
	k.tube(t0, t1, hw * 0.26, hw * 0.19, hand, 6)
	k.tube(t1, t1 + Vector3(0, -hw * 0.55, -hw * 0.3), hw * 0.19, hw * 0.12, hand, 6)
	k.paint(Vector3(0, -f - hw * 2.0, -0.02), hw * 2.3, BLOOD, 0.85)
	k.mottle(0.24)
	return k.build(ZombieLook.material())


static func _build(kind: String, variant: int) -> Dictionary:
	var d: Dictionary = DIMS.get(kind, DIMS["normal"])
	var look := _look(kind, variant)
	var thick_l := 1.0
	var thick_r := 1.0
	var claw := 0.0
	if kind == "mutant" or kind == "boss":
		thick_l = 1.75
		thick_r = 0.85
		claw = 0.14
	elif kind == "runner":
		claw = 0.08
	var parts := {
		"hips": _hips(d, look),
		"legL": _thigh(d, look, -1.0), "legR": _thigh(d, look, 1.0),
		"kneeL": _shin(d, look, -1.0), "kneeR": _shin(d, look, 1.0),
		"spine": _belly(d, look, kind), "chest": _chest(d, look, kind),
		"head": _head(d, look, kind), "jaw": _jaw(d, look),
		"armL": _upper_arm(d, look, -1.0, thick_l), "armR": _upper_arm(d, look, 1.0, thick_r),
		"elbowL": _forearm(d, look, -1.0, thick_l, claw), "elbowR": _forearm(d, look, 1.0, thick_r, claw),
		"eyes": _eyes(d, look, kind == "mutant" or kind == "boss"),
	}
	return {"parts": parts, "dims": d}
