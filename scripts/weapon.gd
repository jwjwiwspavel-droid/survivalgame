extends Node
## Пистолет: стрельба лучом из камеры, магазин, перезарядка, отдача, звук и подробная модель с руками.
## Перезарядка по фазам (p = 0..1): наклон оружия -> старый магазин выпадает -> левая рука подносит
## новый -> вставляет -> берётся за затвор, оттягивает и отпускает -> оружие возвращается.

signal ammo_changed

var damage := 25.0
var shot_range := 80.0
var hold_pos := Vector3(0.26, -0.27, -0.55)
var aim_pos := Vector3(0.0, -0.085, -0.5)
const GRIP_TILT := -0.2
const Hearing := preload("res://scripts/hearing.gd")
const MeshMerge := preload("res://scripts/mesh_merge.gd")
var mag_rest_y := -0.2
var mag_rest_z := 0.115
var hand_off := Vector3(-0.18, -0.55, 0.3)
var hand_mag := Vector3(-0.005, -0.265, 0.125)
var hand_slide := Vector3(-0.075, 0.025, 0.06)
var title := "ПИСТОЛЕТ"
var pellets := 1
var spread := 0.0
var ammo_mult := 1.0
var kick := 1.0
var pump_action := false
var muzzle_z := -0.22
var time_full := 2.0
var time_tactical := 1.6
var support: Node3D      # левая рука на цевье (у длинного оружия)
var enabled := true
var head_mult := 2.5
var head_t := 0.0     # таймер надписи «в голову», читает hud.gd

var mag := 12
var mag_size := 12
var reserve := 36
var fire_interval := 0.28
var reload_time := 2.0
var fire_cd := 0.0
var reload_left := 0.0
var recoil := 0.0
var aim_t := 0.0
var aiming := false  # main.gd выставляет из кнопки «Прицел»
var flash_t := 0.0
var ev_i := 0         # сколько событий перезарядки уже сыграно
var rl_pos := Vector3.ZERO   # поза оружия во время перезарядки
var rl_rot := Vector3.ZERO
var rl_slide := 0.0
var jolt := 0.0       # встряска от щелчков и ударов по магазину
var mag_tilt := 0.0
var mag_dropped := false
var pump_pending := false
var drops: Array = []        # пул выпавших магазинов
var drop_i := 0
var hit_t := 0.0     # таймер хитмаркера, читает hud.gd
var hit_kill := false

# живые анимации
var rig: Node3D          # покачивание и инерция всего оружия вместе с руками
var hammer: Node3D
var trigger: Node3D
var casings: Array = []  # пул гильз
var puffs: Array = []    # пул дымков
var casing_i := 0
var puff_i := 0
var trig_t := 0.0
var kick_roll := 0.0
var draw_t := 0.0        # доставание оружия 0..1
var bob_t := 0.0
var breath_t := 0.0
var move_w := 0.0
var sprint_w := 0.0
var sway := Vector2.ZERO
var last_ang := Vector3.ZERO
var idle_t := 0.0
var inspect_t := -1.0    # < 0 — осмотр не идёт
var empty_reload := false

const INSPECT_TIME := 2.8

var player
var camera: Camera3D
var model: Node3D
var slide: Node3D
var mag_node: Node3D
var hand_l: Node3D
var new_mag: Node3D
var flash: Node3D
var flash_light: OmniLight3D
var shot_player: AudioStreamPlayer
var boom_player: AudioStreamPlayer
var click_player: AudioStreamPlayer
var hit_player: AudioStreamPlayer


func setup(p, cam: Camera3D) -> void:
	player = p
	camera = cam
	rig = Node3D.new()   # общий для всех стволов, до сборки модели
	camera.add_child(rig)
	_build_model()
	mag_tilt = mag_node.rotation.x
	shot_player = _make_player(_noise(0.12, 28.0, 22050), -2.0)
	boom_player = _make_player(_noise(0.35, 8.0, 8000), -4.0)
	click_player = _make_player(_noise(0.05, 60.0, 22050), -8.0)
	hit_player = _make_player(_noise(0.03, 12.0, 44100), -6.0)


func _make_player(stream: AudioStream, volume: float) -> AudioStreamPlayer:
	var ap := AudioStreamPlayer.new()
	ap.stream = stream
	ap.volume_db = volume
	add_child(ap)
	return ap


func _mat(color: Color, metal: float = 0.0, rough: float = 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = metal
	m.roughness = rough
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot_x: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	mi.rotation.x = rot_x
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _build_model() -> void:
	model = Node3D.new()
	model.position = hold_pos
	rig.add_child(model)

	var steel := _mat(Color(0.14, 0.14, 0.16), 0.8, 0.35)
	var dark := _mat(Color(0.05, 0.05, 0.06), 0.6, 0.5)
	var poly := _mat(Color(0.1, 0.1, 0.11), 0.1, 0.7)
	var grip_mat := _mat(Color(0.12, 0.1, 0.09), 0.0, 0.95)
	var skin := _mat(Color(0.78, 0.58, 0.46), 0.0, 0.9)
	var sleeve := _mat(Color(0.22, 0.26, 0.2), 0.0, 0.95)

	# рама и подствольный выступ
	_box(model, Vector3(0.055, 0.045, 0.27), Vector3(0, -0.03, 0.0), poly)
	_box(model, Vector3(0.04, 0.02, 0.1), Vector3(0, -0.058, -0.08), poly)

	# затвор: откатывается при выстреле и при перезарядке
	slide = Node3D.new()
	slide.position = Vector3(0, 0.025, 0)
	model.add_child(slide)
	_box(slide, Vector3(0.065, 0.055, 0.285), Vector3.ZERO, steel)
	_box(slide, Vector3(0.067, 0.01, 0.285), Vector3(0, 0.03, 0), dark)
	_box(slide, Vector3(0.016, 0.02, 0.02), Vector3(0, 0.04, -0.125), dark)
	_box(slide, Vector3(0.04, 0.016, 0.02), Vector3(0, 0.038, 0.125), dark)
	_box(slide, Vector3(0.026, 0.026, 0.04), Vector3(0, 0.0, -0.16), dark)
	_box(slide, Vector3(0.004, 0.02, 0.05), Vector3(0.034, 0.012, -0.02), dark)
	for i in 4:
		for sx in [-1.0, 1.0]:
			_box(slide, Vector3(0.004, 0.04, 0.008), Vector3(0.034 * sx, 0.0, 0.05 + i * 0.02), dark)

	# спусковая скоба, спуск, курок
	_box(model, Vector3(0.012, 0.012, 0.075), Vector3(0, -0.078, -0.02), dark)
	_box(model, Vector3(0.012, 0.035, 0.012), Vector3(0, -0.06, -0.055), dark)
	trigger = Node3D.new()
	trigger.position = Vector3(0, -0.045, 0.0)
	model.add_child(trigger)
	_box(trigger, Vector3(0.01, 0.028, 0.009), Vector3(0, -0.013, 0.0), dark, 0.15)
	hammer = Node3D.new()
	hammer.position = Vector3(0, 0.02, 0.145)
	model.add_child(hammer)
	_box(hammer, Vector3(0.012, 0.028, 0.014), Vector3(0, 0.015, 0.0), dark)
	_box(hammer, Vector3(0.014, 0.008, 0.018), Vector3(0, 0.03, 0.006), steel)

	# рукоять и магазин в рукояти
	_box(model, Vector3(0.05, 0.14, 0.065), Vector3(0, -0.11, 0.095), grip_mat, GRIP_TILT)
	mag_node = Node3D.new()
	mag_node.position = Vector3(0, mag_rest_y, mag_rest_z)
	mag_node.rotation.x = GRIP_TILT
	model.add_child(mag_node)
	_box(mag_node, Vector3(0.042, 0.07, 0.052), Vector3.ZERO, dark)
	_box(mag_node, Vector3(0.048, 0.012, 0.058), Vector3(0, -0.04, 0), poly)

	# правая рука: кисть, пальцы, предплечье в рукаве
	_box(model, Vector3(0.062, 0.05, 0.075), Vector3(0.004, -0.115, 0.115), skin, GRIP_TILT)
	_box(model, Vector3(0.016, 0.03, 0.06), Vector3(0.036, -0.1, 0.085), skin, GRIP_TILT)
	for k in 3:
		_box(model, Vector3(0.056, 0.022, 0.026), Vector3(0, -0.092 - k * 0.028, 0.06 - k * 0.006), skin, GRIP_TILT)
	_box(model, Vector3(0.075, 0.075, 0.4), Vector3(0.04, -0.19, 0.4), sleeve, 0.4)
	_box(model, Vector3(0.08, 0.02, 0.05), Vector3(0.04, -0.15, 0.2), skin, 0.4)

	_build_reload_hand(skin, sleeve)
	_box(new_mag, Vector3(0.042, 0.07, 0.052), Vector3.ZERO, dark)
	_box(new_mag, Vector3(0.048, 0.012, 0.058), Vector3(0, -0.04, 0), poly)

	_build_details(steel, dark, poly, skin, sleeve)
	_build_effects()
	_build_flash()


func _enter_tree() -> void:
	add_to_group("weapons")


func _build_reload_hand(skin: Material, sleeve: Material) -> void:
	# левая рука с новым магазином: видна только во время перезарядки
	hand_l = Node3D.new()
	hand_l.position = hand_off
	hand_l.visible = false
	model.add_child(hand_l)
	_box(hand_l, Vector3(0.06, 0.025, 0.08), Vector3.ZERO, skin)
	_box(hand_l, Vector3(0.02, 0.05, 0.03), Vector3(-0.04, 0.03, -0.01), skin)
	_box(hand_l, Vector3(0.02, 0.05, 0.03), Vector3(0.04, 0.03, -0.01), skin)
	_box(hand_l, Vector3(0.075, 0.075, 0.4), Vector3(-0.03, -0.07, 0.3), sleeve, 0.5)
	new_mag = Node3D.new()
	new_mag.position = Vector3(0.005, 0.065, -0.01)
	new_mag.rotation.x = GRIP_TILT
	hand_l.add_child(new_mag)


func _build_flash() -> void:
	# вспышка выстрела: крест из двух планок + короткая вспышка света
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(1.0, 0.85, 0.4)
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.emission_enabled = true
	fm.emission = Color(1.0, 0.7, 0.2)
	fm.emission_energy_multiplier = 4.0
	flash = Node3D.new()
	flash.position = Vector3(0, 0.025, muzzle_z + 0.01)
	flash.visible = false
	model.add_child(flash)
	_box(flash, Vector3(0.15, 0.03, 0.01), Vector3.ZERO, fm)
	_box(flash, Vector3(0.03, 0.15, 0.01), Vector3.ZERO, fm)
	flash_light = OmniLight3D.new()
	flash_light.position = Vector3(0, 0.05, -0.3)
	flash_light.omni_range = 7.0
	flash_light.light_energy = 2.5
	flash_light.light_color = Color(1.0, 0.75, 0.4)
	flash_light.shadow_enabled = false
	flash_light.visible = false
	model.add_child(flash_light)


## Убрать или достать оружие.
func set_active(on: bool) -> void:
	enabled = on
	rig.visible = on
	set_process(on)
	reload_left = 0.0
	flash_t = 0.0
	flash.visible = false
	flash_light.visible = false
	pump_pending = false
	for m in drops:
		m["node"].visible = false
		m["life"] = 0.0
	for c in casings:
		c["node"].visible = false
		c["life"] = 0.0
	for d in puffs:
		d["node"].visible = false
		d["life"] = 0.0
	if on:
		draw_t = 0.0
		inspect_t = -1.0
		idle_t = 0.0
		last_ang = camera.global_rotation


static func _noise(length: float, decay: float, rate: int) -> AudioStreamWAV:
	var n := int(length * rate)
	var data := PackedByteArray()
	data.resize(n)
	for i in n:
		var t := float(i) / float(n)
		var s := randf() * 2.0 - 1.0
		var v := s * exp(-t * decay)
		data[i] = clampi(int(v * 120.0) + 128, 0, 255)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_8_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w


func _cyl(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 10
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


## Мелкие детали пистолета, перчатки, часы.
func _build_details(steel: Material, dark: Material, poly: Material, skin: Material, sleeve: Material) -> void:
	var brass := _mat(Color(0.82, 0.62, 0.22), 0.9, 0.3)
	var glove := _mat(Color(0.09, 0.09, 0.09), 0.0, 0.85)
	var worn := _mat(Color(0.45, 0.46, 0.5), 0.9, 0.3)
	var dot := _mat(Color(0.3, 1.0, 0.4))
	dot.emission_enabled = true
	dot.emission = Color(0.3, 1.0, 0.4)
	dot.emission_energy_multiplier = 2.0
	var along_x := Vector3(0, 0, PI * 0.5)
	var along_z := Vector3(PI * 0.5, 0, 0)

	# затвор: верхняя планка, передние насечки, окно выброса с патроном, светящиеся точки прицела
	_box(slide, Vector3(0.022, 0.006, 0.2), Vector3(0, 0.037, 0), steel)
	for i in 9:
		_box(slide, Vector3(0.022, 0.002, 0.004), Vector3(0, 0.041, -0.085 + i * 0.022), dark)
	for i in 3:
		for sx in [-1.0, 1.0]:
			_box(slide, Vector3(0.004, 0.038, 0.006), Vector3(0.034 * sx, 0.0, -0.11 + i * 0.016), dark)
	_box(slide, Vector3(0.003, 0.012, 0.03), Vector3(0.0355, 0.012, -0.02), brass)
	_box(slide, Vector3(0.005, 0.004, 0.056), Vector3(0.034, 0.025, -0.02), worn)
	_box(slide, Vector3(0.005, 0.005, 0.003), Vector3(0, 0.046, -0.114), dot)
	for sx in [-1.0, 1.0]:
		_box(slide, Vector3(0.006, 0.02, 0.012), Vector3(0.013 * sx, 0.05, 0.128), dark)
		_box(slide, Vector3(0.005, 0.005, 0.003), Vector3(0.013 * sx, 0.053, 0.135), dot)
		_box(slide, Vector3(0.003, 0.003, 0.285), Vector3(0.033 * sx, -0.022, 0), worn)

	# дуло: канал ствола и направляющий стержень
	_cyl(slide, 0.012, 0.012, Vector3(0, 0.0, -0.182), worn, along_z)
	_cyl(slide, 0.007, 0.014, Vector3(0, 0.0, -0.184), dark, along_z)
	_cyl(model, 0.008, 0.02, Vector3(0, -0.018, -0.142), steel, along_z)

	# рама: штифты, затворная задержка, кнопка магазина, предохранитель, пазы планки
	for sx in [-1.0, 1.0]:
		_cyl(model, 0.005, 0.004, Vector3(0.029 * sx, -0.03, -0.045), worn, along_x)
		_cyl(model, 0.005, 0.004, Vector3(0.029 * sx, -0.028, 0.075), worn, along_x)
		_box(model, Vector3(0.005, 0.01, 0.05), Vector3(0.03 * sx, -0.016, 0.02), steel)
		_box(model, Vector3(0.007, 0.014, 0.022), Vector3(0.03 * sx, -0.022, 0.11), steel, -0.3)
	_cyl(model, 0.008, 0.006, Vector3(-0.028, -0.062, 0.048), steel, along_x)
	for i in 4:
		_box(model, Vector3(0.044, 0.004, 0.008), Vector3(0, -0.07, -0.115 + i * 0.022), dark)

	# накладки рукояти с насечкой и винтами
	for sx in [-1.0, 1.0]:
		_box(model, Vector3(0.005, 0.105, 0.048), Vector3(0.027 * sx, -0.112, 0.096), poly, GRIP_TILT)
		for i in 6:
			_box(model, Vector3(0.003, 0.003, 0.044), Vector3(0.031 * sx, -0.075 - i * 0.015, 0.089 + i * 0.003), dark, GRIP_TILT)
		_cyl(model, 0.006, 0.004, Vector3(0.031 * sx, -0.068, 0.088), worn, along_x)
		_cyl(model, 0.006, 0.004, Vector3(0.031 * sx, -0.158, 0.106), worn, along_x)

	# магазины: отверстия для счёта патронов и верхний патрон
	for m in [mag_node, new_mag]:
		for i in 3:
			_box(m, Vector3(0.044, 0.006, 0.006), Vector3(0, 0.018 - i * 0.018, 0.012), brass)
		_cyl(m, 0.008, 0.032, Vector3(0, 0.04, -0.004), brass, along_z)
		_cyl(m, 0.006, 0.012, Vector3(0, 0.04, -0.025), worn, along_z)

	# правая рука: тактическая перчатка без пальцев
	_box(model, Vector3(0.07, 0.038, 0.06), Vector3(0.006, -0.128, 0.13), glove, GRIP_TILT)
	for k in 3:
		_box(model, Vector3(0.062, 0.024, 0.016), Vector3(0, -0.092 - k * 0.028, 0.053 - k * 0.006), glove, GRIP_TILT)
		_box(model, Vector3(0.016, 0.02, 0.022), Vector3(-0.034, -0.092 - k * 0.028, 0.068 - k * 0.006), skin, GRIP_TILT)
	_box(model, Vector3(0.018, 0.018, 0.04), Vector3(0.036, -0.092, 0.048), skin)
	_box(model, Vector3(0.09, 0.09, 0.035), Vector3(0.04, -0.162, 0.25), glove, 0.4)

	_decorate_reload_hand(glove, skin, sleeve)

	# фонарь под стволом и клеймо на затворе
	_box(model, Vector3(0.034, 0.03, 0.07), Vector3(0, -0.068, -0.1), dark)
	_cyl(model, 0.017, 0.02, Vector3(0, -0.068, -0.145), steel, along_z)
	_cyl(model, 0.012, 0.005, Vector3(0, -0.068, -0.157), dot, along_z)
	for i in 5:
		_box(slide, Vector3(0.002, 0.008, 0.005), Vector3(-0.0338, 0.008, -0.075 + i * 0.011), worn)


func _decorate_reload_hand(glove: Material, skin: Material, sleeve: Material) -> void:
	var dark := _mat(Color(0.05, 0.05, 0.06), 0.6, 0.5)
	var worn := _mat(Color(0.45, 0.46, 0.5), 0.9, 0.3)
	var face := _glow(Color(0.3, 1.0, 0.4), 2.0)
	_box(hand_l, Vector3(0.068, 0.012, 0.07), Vector3(0, -0.018, 0.01), glove)
	for k in 4:
		var x := -0.024 + k * 0.016
		_box(hand_l, Vector3(0.014, 0.018, 0.04), Vector3(x, 0.004, -0.052), skin)
		_box(hand_l, Vector3(0.015, 0.02, 0.018), Vector3(x, 0.004, -0.034), glove)
		_box(hand_l, Vector3(0.012, 0.008, 0.014), Vector3(x, -0.026, -0.022), dark)
	_box(hand_l, Vector3(0.092, 0.092, 0.035), Vector3(-0.025, -0.052, 0.17), sleeve, 0.5)
	_box(hand_l, Vector3(0.086, 0.086, 0.022), Vector3(-0.022, -0.04, 0.125), dark, 0.5)
	_cyl(hand_l, 0.022, 0.012, Vector3(-0.022, 0.008, 0.11), worn, Vector3(0.5, 0, 0))
	_cyl(hand_l, 0.017, 0.014, Vector3(-0.022, 0.01, 0.11), face, Vector3(0.5, 0, 0))


## Пальцы правой руки на рукояти длинного оружия.
func _decorate_grip_hand(glove: Material) -> void:
	var skin := _mat(Color(0.78, 0.58, 0.46), 0.0, 0.9)
	var dark := _mat(Color(0.05, 0.05, 0.06), 0.3, 0.7)
	for k in 3:
		var y := -0.07 - k * 0.022
		var z := 0.082 + k * 0.009
		_box(model, Vector3(0.064, 0.019, 0.018), Vector3(0.002, y, z), glove, -0.4)
		_box(model, Vector3(0.016, 0.017, 0.022), Vector3(-0.034, y, z + 0.014), skin, -0.4)
		_box(model, Vector3(0.008, 0.012, 0.014), Vector3(0.037, y, z + 0.008), dark, -0.4)
	_box(model, Vector3(0.014, 0.016, 0.055), Vector3(0.024, -0.047, 0.078), skin)
	_box(model, Vector3(0.018, 0.02, 0.058), Vector3(-0.036, -0.05, 0.12), glove, -0.2)
	_box(model, Vector3(0.094, 0.094, 0.03), Vector3(0.048, -0.134, 0.255), dark, 0.4)


## Тонкое кольцо (прицел, антабка).
func _ring(parent: Node3D, inner: float, outer: float, pos: Vector3, mat: Material, rot: Vector3 = Vector3(PI * 0.5, 0, 0)) -> void:
	var mi := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = inner
	torus.outer_radius = outer
	torus.rings = 20
	torus.ring_segments = 6
	mi.mesh = torus
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _glow(color: Color, energy: float) -> StandardMaterial3D:
	var m := _mat(color)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m


## Пулы гильз и дымков: создаются один раз и переиспользуются.
func _build_effects() -> void:
	# модель готова: склеиваем детали (до копирования магазина)
	MeshMerge.merge(model, "gun_" + title)
	# копии магазина, которые падают при перезарядке
	for i in 2:
		var fallen: Node3D = mag_node.duplicate()
		fallen.visible = false
		camera.add_child(fallen)
		drops.append({"node": fallen, "vel": Vector3.ZERO, "spin": Vector3.ZERO, "life": 0.0})
	for i in 8:
		var shell := Node3D.new()
		camera.add_child(shell)
		_shell_model(shell)
		shell.visible = false
		casings.append({"node": shell, "vel": Vector3.ZERO, "spin": Vector3.ZERO, "life": 0.0})
	for i in 6:
		var sm := SphereMesh.new()
		sm.radius = 0.02
		sm.height = 0.04
		sm.radial_segments = 8
		sm.rings = 4
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.7, 0.7, 0.7, 0.0)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var puff := MeshInstance3D.new()
		puff.mesh = sm
		puff.material_override = m
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		puff.visible = false
		camera.add_child(puff)
		puffs.append({"node": puff, "mat": m, "life": 0.0})


func _throw_shell() -> void:
	var c: Dictionary = casings[casing_i]
	casing_i = (casing_i + 1) % casings.size()
	var shell: Node3D = c["node"]
	shell.position = rig.transform * (model.transform * Vector3(0.045, 0.02, -0.02))
	shell.visible = true
	c["vel"] = Vector3(randf_range(0.6, 0.95), randf_range(0.7, 1.1), randf_range(-0.05, 0.25))
	c["spin"] = Vector3(randf_range(-18.0, 18.0), randf_range(-18.0, 18.0), randf_range(-18.0, 18.0))
	c["life"] = 0.7


func _smoke() -> void:
	var muzzle: Vector3 = rig.transform * (model.transform * Vector3(0, 0.025, muzzle_z))
	for i in 2:
		var d: Dictionary = puffs[puff_i]
		puff_i = (puff_i + 1) % puffs.size()
		var puff: MeshInstance3D = d["node"]
		puff.position = muzzle + Vector3(randf_range(-0.01, 0.01), randf_range(-0.01, 0.01), -0.03 * i)
		puff.visible = true
		d["life"] = 0.5


func _shell_model(shell: Node3D) -> void:
	var brass := _mat(Color(0.85, 0.65, 0.25), 0.9, 0.3)
	_cyl(shell, 0.006, 0.024, Vector3.ZERO, brass, Vector3(PI * 0.5, 0, 0))


func _update_effects(delta: float) -> void:
	for m in drops:
		if m["life"] <= 0.0:
			continue
		m["life"] -= delta
		m["vel"] += Vector3(0, -3.2, 0) * delta
		var fallen: Node3D = m["node"]
		fallen.position += m["vel"] * delta
		fallen.rotation += m["spin"] * delta
		if m["life"] <= 0.0:
			fallen.visible = false
	for c in casings:
		if c["life"] <= 0.0:
			continue
		c["life"] -= delta
		c["vel"] += Vector3(0, -4.5, 0) * delta
		var shell: Node3D = c["node"]
		shell.position += c["vel"] * delta
		shell.rotation += c["spin"] * delta
		if c["life"] <= 0.0:
			shell.visible = false
	for d in puffs:
		if d["life"] <= 0.0:
			continue
		d["life"] -= delta
		var k := clampf(d["life"] / 0.5, 0.0, 1.0)
		var puff: MeshInstance3D = d["node"]
		puff.position += Vector3(0, 0.09, -0.1) * delta
		puff.scale = Vector3.ONE * (1.0 + (1.0 - k) * 2.5)
		var m: StandardMaterial3D = d["mat"]
		m.albedo_color.a = 0.28 * k
		if d["life"] <= 0.0:
			puff.visible = false


## Покачивание при ходьбе, дыхание, инерция при повороте, поза бега, доставание.
func _update_rig(delta: float) -> void:
	var v: Vector3 = player.velocity
	var spd := Vector2(v.x, v.z).length()
	var grounded: bool = player.is_on_floor()
	move_w = lerpf(move_w, clampf(spd / 4.0, 0.0, 1.0) if grounded else 0.0, 8.0 * delta)
	sprint_w = lerpf(sprint_w, 1.0 if spd > 4.6 and not aiming and reload_left <= 0.0 else 0.0, 8.0 * delta)
	bob_t += delta * (5.0 + spd * 1.3)
	breath_t += delta
	draw_t = minf(1.0, draw_t + delta / 0.6)

	var ang := camera.global_rotation
	var turn := Vector2(wrapf(ang.y - last_ang.y, -PI, PI), ang.x - last_ang.x)
	last_ang = ang
	var goal := Vector2(clampf(-turn.x * 1.4, -0.09, 0.09), clampf(-turn.y * 1.4, -0.07, 0.07))
	sway = sway.lerp(goal, clampf(9.0 * delta, 0.0, 1.0))

	var calm := 1.0 - 0.85 * aim_t
	var bob := Vector3(sin(bob_t) * 0.014, -absf(cos(bob_t)) * 0.012, 0.0) * move_w
	var breath := Vector3(0.0, sin(breath_t * 1.8) * 0.003, 0.0) * (1.0 - move_w)
	var lower := 1.0 - _ease(draw_t)
	var air := 0.0 if grounded else clampf(v.y * 0.006, -0.025, 0.025)
	rig.position = (bob + breath + Vector3(sway.x * 0.35, sway.y * 0.35 - air, 0.0)) * calm
	rig.position += Vector3(-0.04 * sprint_w, -0.05 * sprint_w - 0.4 * lower, 0.05 * sprint_w)
	rig.rotation = Vector3(sway.y * 0.5, sway.x * 0.6 + 0.22 * sprint_w, sway.x * 0.8 + sin(bob_t) * 0.02 * move_w) * calm

	# осмотр оружия после долгого простоя
	var busy := spd > 0.3 or aiming or reload_left > 0.0 or turn.length() > 0.01
	if busy:
		idle_t = 0.0
		inspect_t = -1.0
	elif inspect_t < 0.0:
		idle_t += delta
		if idle_t > 9.0:
			inspect_t = 0.0
	else:
		inspect_t += delta
		if inspect_t >= INSPECT_TIME:
			inspect_t = -1.0
			idle_t = 0.0


# ---------- анимация ----------

func _seg(p: float, a: float, b: float) -> float:
	return clampf((p - a) / (b - a), 0.0, 1.0)


func _ease(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)


func _click(pitch: float) -> void:
	click_player.pitch_scale = pitch
	click_player.play()


func _process(delta: float) -> void:
	fire_cd = maxf(0.0, fire_cd - delta)
	recoil = lerpf(recoil, 0.0, 10.0 * delta)
	hit_t = maxf(0.0, hit_t - delta)
	head_t = maxf(0.0, head_t - delta)
	aim_t = lerpf(aim_t, 1.0 if aiming else 0.0, 12.0 * delta)
	if reload_left > 0.0:
		reload_left -= delta
		if reload_left <= 0.0:
			_finish_reload()
	if flash_t > 0.0:
		flash_t -= delta
		if flash_t <= 0.0:
			flash.visible = false
			flash_light.visible = false
	trig_t = maxf(0.0, trig_t - delta)
	kick_roll = lerpf(kick_roll, 0.0, 9.0 * delta)
	if model == null:
		return
	_update_rig(delta)
	_update_effects(delta)

	var reloading := reload_left > 0.0
	var p := 0.0
	if reloading:
		p = 1.0 - reload_left / reload_time

	jolt = lerpf(jolt, 0.0, 11.0 * delta)
	rl_pos = Vector3.ZERO
	rl_rot = Vector3.ZERO
	rl_slide = 0.0
	hand_l.visible = false
	hand_l.rotation = Vector3.ZERO
	mag_node.visible = true
	mag_node.position = Vector3(0, mag_rest_y, mag_rest_z)
	mag_node.rotation = Vector3(mag_tilt, 0, 0)
	if reloading:
		var events := _events()
		while ev_i < events.size() and p >= events[ev_i][0]:
			_click(events[ev_i][1])
			jolt += events[ev_i][2]
			ev_i += 1
		_animate_reload(p)

	# осмотр: сначала показываем левый бок, потом правый
	var look_a := 0.0
	var look_b := 0.0
	if inspect_t >= 0.0:
		var q := inspect_t / INSPECT_TIME
		look_a = _ease(_seg(q, 0.0, 0.2)) - _ease(_seg(q, 0.4, 0.55))
		look_b = _ease(_seg(q, 0.45, 0.62)) - _ease(_seg(q, 0.82, 1.0))
	var lower := 1.0 - _ease(draw_t)
	model.rotation.x = lerpf(model.rotation.x, rl_rot.x + jolt * 0.1 + recoil * 0.16 * kick - 0.8 * lower + 0.15 * look_b, 16.0 * delta)
	model.rotation.y = lerpf(model.rotation.y, rl_rot.y + 0.75 * look_a - 0.45 * look_b, 14.0 * delta)
	model.rotation.z = lerpf(model.rotation.z, rl_rot.z + kick_roll + 0.5 * look_a - 0.9 * look_b, 14.0 * delta)
	var rest := hold_pos.lerp(aim_pos, aim_t)
	var look := maxf(look_a, look_b)
	model.position = rest + rl_pos + Vector3(-0.1 * look, jolt * 0.02 + recoil * 0.015 + 0.05 * look, recoil * 0.07 * kick)

	# курок взведён, после выстрела бьёт вперёд; спуск прожимается
	hammer.rotation.x = 0.7 if trig_t <= 0.0 and mag > 0 else 0.1
	trigger.rotation.x = -0.45 * clampf(trig_t / 0.12, 0.0, 1.0)

	# затвор: отдача, положение при перезарядке, задержка при пустом магазине
	var slide_back := maxf(recoil * 0.05, rl_slide)
	if mag <= 0 and not reloading:
		slide_back = maxf(slide_back, 0.05)
	# дробовик: после выстрела цевьё ходит назад и вперёд, вылетает гильза
	if pump_action and fire_cd > 0.0 and not reloading:
		var since := fire_interval - fire_cd
		slide_back = 0.09 * sin(clampf((since - 0.2) / 0.45, 0.0, 1.0) * PI)
		if pump_pending and since >= 0.4:
			pump_pending = false
			_throw_shell()
			_click(0.7)
	slide.position.z = slide_back
	if support:
		support.visible = not hand_l.visible


## Звуки перезарядки: [доля времени, высота щелчка, сила встряски].
func _events() -> Array:
	var list := [[0.14, 0.8, 0.15], [0.6, 1.0, 0.5], [0.66, 1.2, 0.7]]
	if empty_reload:
		list.append_array([[0.84, 1.5, 0.2], [0.88, 1.35, 0.9]])
	return list


## Перезарядка пистолета: выброс магазина, новый снизу, добить ладонью, передёрнуть затвор.
func _animate_reload(p: float) -> void:
	var z := Vector3.ZERO
	var tilt := Vector3(0.38, 0.12, -0.55)
	var rack := Vector3(0.12, 0.3, 0.4)
	var rot_keys := [[0.0, z], [0.13, tilt], [0.57, tilt], [0.66, tilt + Vector3(0.1, 0, 0.05)]]
	if empty_reload:
		rot_keys.append_array([[0.76, rack], [0.9, rack], [1.0, z]])
	else:
		rot_keys.append_array([[0.8, Vector3(0.05, 0.25, 0.25)], [1.0, z]])
	rl_rot = _track(p, rot_keys)
	rl_pos = _track(p, [[0.0, z], [0.13, Vector3(-0.05, 0.05, 0.02)], [0.66, Vector3(-0.05, 0.05, 0.02)], [0.9, Vector3(-0.03, 0.02, 0.03)], [1.0, z]])

	if p < 0.16:
		mag_node.position.y -= 0.07 * _ease(_seg(p, 0.11, 0.16))
	elif p < 0.6:
		_drop_mag_once()
		mag_node.visible = false

	var below := hand_mag + Vector3(-0.03, -0.14, 0.02)
	var keys := [[0.18, hand_off], [0.45, below], [0.56, hand_mag + Vector3(0, -0.045, 0)], [0.6, hand_mag], [0.63, hand_mag + Vector3(0, -0.035, 0)], [0.66, hand_mag + Vector3(0, 0.012, 0)]]
	if empty_reload:
		keys.append_array([[0.78, hand_slide], [0.85, hand_slide + Vector3(0, 0, 0.065)], [0.89, hand_slide + Vector3(-0.06, 0.02, 0.08)], [1.0, hand_off]])
		hand_l.rotation = _track(p, [[0.66, z], [0.77, Vector3(0, 0, -1.4)], [0.88, Vector3(0, 0, -1.4)], [1.0, z]])
		if p < 0.78:
			rl_slide = 0.05
		elif p < 0.87:
			rl_slide = 0.05 + 0.018 * _seg(p, 0.79, 0.85)
		else:
			rl_slide = 0.068 * (1.0 - _seg(p, 0.87, 0.89))
	else:
		keys.append_array([[0.74, hand_mag], [0.96, hand_off]])
	hand_l.position = _track(p, keys)
	hand_l.visible = p > 0.18
	new_mag.visible = p < 0.6


## Плавное движение по ключевым точкам [[время, Vector3], ...].
func _track(t: float, keys: Array) -> Vector3:
	var prev: Array = keys[0]
	if t <= prev[0]:
		return prev[1]
	for i in range(1, keys.size()):
		var key: Array = keys[i]
		if t <= key[0]:
			var a: Vector3 = prev[1]
			var b: Vector3 = key[1]
			return a.lerp(b, _ease(_seg(t, prev[0], key[0])))
		prev = key
	return prev[1]


func _drop_mag_once() -> void:
	if mag_dropped:
		return
	mag_dropped = true
	var d: Dictionary = drops[drop_i]
	drop_i = (drop_i + 1) % drops.size()
	var node: Node3D = d["node"]
	node.position = rig.transform * (model.transform * mag_node.position)
	node.rotation = rig.rotation + model.rotation + mag_node.rotation
	node.visible = true
	d["vel"] = Vector3(randf_range(-0.25, -0.1), -0.15, randf_range(0.0, 0.1))
	d["spin"] = Vector3(randf_range(-3.0, 3.0), randf_range(-2.0, 2.0), randf_range(2.0, 6.0))
	d["life"] = 0.9


## Возвращает true, если выстрел был.
func try_shoot() -> bool:
	if fire_cd > 0.0 or reload_left > 0.0 or camera == null:
		return false
	idle_t = 0.0
	inspect_t = -1.0
	if mag <= 0:
		if reserve <= 0:
			# сухой щелчок: патронов нет совсем
			fire_cd = 0.35
			trig_t = 0.12
			_click(1.8)
		else:
			start_reload()
		return false
	mag -= 1
	fire_cd = fire_interval
	recoil = 1.0
	trig_t = 0.12
	kick_roll = randf_range(-0.07, 0.07)
	if pump_action:
		pump_pending = true   # гильза вылетит при передёргивании
	else:
		_throw_shell()
	_smoke()
	flash_t = 0.05
	flash.rotation.z = randf() * TAU
	flash.visible = true
	flash_light.visible = true
	shot_player.play()
	boom_player.play()
	_raycast()
	ammo_changed.emit()
	return true


func start_reload() -> void:
	if reload_left > 0.0 or mag == mag_size or reserve <= 0:
		return
	empty_reload = mag <= 0
	reload_time = time_full if empty_reload else time_tactical
	reload_left = reload_time
	ev_i = 0
	mag_dropped = false
	idle_t = 0.0
	inspect_t = -1.0


func add_ammo(amount: int) -> void:
	for w in get_tree().get_nodes_in_group("weapons"):
		w.reserve += int(ceil(amount * w.ammo_mult))
	ammo_changed.emit()


func _finish_reload() -> void:
	var take := mini(mag_size - mag, reserve)
	mag += take
	reserve -= take
	ammo_changed.emit()


func _raycast() -> void:
	var from := camera.global_position
	var axes := camera.global_transform.basis
	var space := camera.get_world_3d().direct_space_state
	var any_hit := false
	var any_kill := false
	for i in pellets:
		var dir := -axes.z
		if spread > 0.0:
			dir += axes.x * randf_range(-spread, spread) + axes.y * randf_range(-spread, spread)
		var q := PhysicsRayQueryParameters3D.create(from, from + dir.normalized() * shot_range)
		if player:
			q.exclude = [player.get_rid()]
		var hit := space.intersect_ray(q)
		var end := from + dir.normalized() * shot_range
		if not hit.is_empty():
			end = hit["position"]
		if i == 0:
			var imp = get_tree().get_first_node_in_group("impacts")
			if imp != null:
				imp.tracer(camera.to_global(Vector3(0.22, -0.16, -0.9)), end)
		if not hit.is_empty() and hit.has("collider"):
			var col = hit["collider"]
			if not col.has_method("take_hit"):
				var imp2 = get_tree().get_first_node_in_group("impacts")
				if imp2 != null:
					imp2.impact(hit["position"], hit["normal"], true)
			if col.has_method("take_hit"):
				any_hit = true
				if col.take_hit(damage, hit["position"], head_mult, 1, from):
					any_kill = true
				if col.last_headshot:
					head_t = 0.7
	if any_hit:
		hit_t = 0.22
		hit_kill = any_kill
		hit_player.play()
	# выстрел слышно за 48 м: зомби в этом радиусе бегут к источнику
	Hearing.emit(get_tree(), from, 48.0, true)
