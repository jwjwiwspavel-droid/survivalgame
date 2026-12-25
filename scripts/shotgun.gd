extends "res://scripts/weapon.gd"
## Помповый дробовик: 8 дробин за выстрел, заряжается по одному патрону, выстрел прерывает зарядку.

var shells_total := 0
var shells_done := 0


func _init() -> void:
	title = "ДРОБОВИК"
	damage = 13.0
	pellets = 8
	spread = 0.05
	shot_range = 45.0
	mag = 6
	mag_size = 6
	reserve = 24
	fire_interval = 0.9
	time_full = 2.6
	time_tactical = 2.0
	ammo_mult = 0.5
	kick = 1.7
	pump_action = true
	muzzle_z = -0.62
	hold_pos = Vector3(0.2, -0.23, -0.42)
	aim_pos = Vector3(0.0, -0.095, -0.4)
	mag_rest_y = -0.1
	mag_rest_z = -0.04
	hand_mag = Vector3(-0.005, -0.125, 0.0)
	hand_slide = Vector3(-0.07, 0.03, 0.05)


func _build_model() -> void:
	model = Node3D.new()
	model.position = hold_pos
	rig.add_child(model)
	var steel := _mat(Color(0.16, 0.16, 0.18), 0.85, 0.3)
	var dark := _mat(Color(0.06, 0.06, 0.07), 0.5, 0.5)
	var wood := _mat(Color(0.36, 0.19, 0.08), 0.0, 0.55)
	var glove := _mat(Color(0.09, 0.09, 0.09), 0.0, 0.85)
	var sleeve := _mat(Color(0.22, 0.26, 0.2), 0.0, 0.95)
	var brass := _mat(Color(0.82, 0.62, 0.22), 0.9, 0.3)
	var red := _mat(Color(0.65, 0.08, 0.05), 0.0, 0.6)
	var along_z := Vector3(PI * 0.5, 0, 0)

	_box(model, Vector3(0.07, 0.085, 0.24), Vector3(0, -0.005, 0.02), steel)
	_cyl(model, 0.022, 0.5, Vector3(0, 0.022, -0.35), steel, along_z)
	_cyl(model, 0.018, 0.4, Vector3(0, -0.022, -0.3), dark, along_z)
	_cyl(model, 0.027, 0.025, Vector3(0, 0.022, -0.6), dark, along_z)
	_box(model, Vector3(0.008, 0.012, 0.008), Vector3(0, 0.052, -0.58), brass)
	_box(model, Vector3(0.03, 0.014, 0.02), Vector3(0, 0.045, 0.1), dark)
	# ребро на стволе, бусинка-мушка, ремённое кольцо и карманы для патронов на прикладе
	_box(model, Vector3(0.012, 0.01, 0.5), Vector3(0, 0.046, -0.35), steel)
	_box(model, Vector3(0.008, 0.012, 0.008), Vector3(0, 0.06, -0.6), brass)
	_cyl(model, 0.012, 0.01, Vector3(0.04, -0.06, 0.24), steel, along_z)
	for i in 2:
		_box(model, Vector3(0.046, 0.05, 0.012), Vector3(0, -0.035 + i * 0.03, 0.2), dark)
	# запасные патроны сбоку
	for i in 4:
		_cyl(model, 0.012, 0.05, Vector3(0.048, -0.005, -0.04 + i * 0.03), red)
		_cyl(model, 0.0125, 0.012, Vector3(0.048, -0.035, -0.04 + i * 0.03), brass)
	# деревянные приклад и рукоять
	_box(model, Vector3(0.05, 0.075, 0.17), Vector3(0, -0.04, 0.22), wood, 0.18)
	_box(model, Vector3(0.055, 0.12, 0.09), Vector3(0, -0.07, 0.33), wood)
	_box(model, Vector3(0.058, 0.125, 0.018), Vector3(0, -0.07, 0.383), dark)
	_box(model, Vector3(0.045, 0.1, 0.05), Vector3(0, -0.085, 0.12), wood, -0.45)
	_box(model, Vector3(0.012, 0.01, 0.08), Vector3(0, -0.07, 0.055), dark)

	trigger = Node3D.new()
	trigger.position = Vector3(0, -0.047, 0.06)
	model.add_child(trigger)
	_box(trigger, Vector3(0.01, 0.028, 0.008), Vector3(0, -0.012, 0), dark)
	hammer = Node3D.new()
	model.add_child(hammer)

	# подвижное цевьё вместе с левой рукой
	slide = Node3D.new()
	model.add_child(slide)
	_cyl(slide, 0.034, 0.15, Vector3(0, -0.022, -0.27), wood, along_z)
	for i in 6:
		_cyl(slide, 0.036, 0.008, Vector3(0, -0.022, -0.325 + i * 0.022), dark, along_z)
	support = Node3D.new()
	slide.add_child(support)
	_box(support, Vector3(0.085, 0.035, 0.08), Vector3(-0.005, -0.07, -0.27), glove)
	for k in 4:
		_box(support, Vector3(0.018, 0.05, 0.016), Vector3(0.042, -0.04, -0.3 + k * 0.02), glove)
	_box(support, Vector3(0.075, 0.075, 0.4), Vector3(-0.12, -0.16, -0.1), sleeve, 0.4)

	mag_node = Node3D.new()   # коробчатого магазина нет: патроны идут в трубку под стволом
	model.add_child(mag_node)

	_box(model, Vector3(0.072, 0.07, 0.075), Vector3(0.004, -0.095, 0.135), glove, -0.4)
	_box(model, Vector3(0.08, 0.08, 0.36), Vector3(0.05, -0.17, 0.34), sleeve, 0.4)

	_shotgun_details(steel, dark, wood, brass)
	_decorate_grip_hand(glove)

	_build_reload_hand(glove, sleeve)
	new_mag.rotation.x = 0.0
	_decorate_reload_hand(glove, _mat(Color(0.78, 0.58, 0.46), 0.0, 0.9), sleeve)
	_shell_model(new_mag)
	_build_effects()
	_build_flash()


func _shotgun_details(steel: Material, dark: Material, wood: Material, brass: Material) -> void:
	var worn := _mat(Color(0.45, 0.46, 0.5), 0.9, 0.3)
	var lens := _glow(Color(1.0, 0.95, 0.75), 1.2)
	var along_z := Vector3(PI * 0.5, 0, 0)
	var along_x := Vector3(0, 0, PI * 0.5)
	# кожух ствола с отверстиями
	_box(model, Vector3(0.038, 0.006, 0.24), Vector3(0, 0.05, -0.27), dark)
	for sx in [-1.0, 1.0]:
		_box(model, Vector3(0.005, 0.02, 0.24), Vector3(0.022 * sx, 0.038, -0.27), dark)
		for i in 6:
			_cyl(model, 0.006, 0.007, Vector3(0.022 * sx, 0.038, -0.37 + i * 0.04), worn, along_x)
	# окно заряжания, подаватель, окно выброса
	_box(model, Vector3(0.036, 0.004, 0.1), Vector3(0, -0.049, -0.01), dark)
	_box(model, Vector3(0.026, 0.004, 0.07), Vector3(0, -0.052, 0.0), brass)
	_box(model, Vector3(0.004, 0.032, 0.085), Vector3(0.0365, 0.01, 0.0), worn)
	for z in [-0.07, 0.08]:
		_cyl(model, 0.005, 0.074, Vector3(0, -0.022, z), worn, along_x)
	# хомуты трубки и крышка магазина
	for z in [-0.4, -0.5]:
		_box(model, Vector3(0.05, 0.08, 0.016), Vector3(0, 0.0, z), steel)
	_cyl(model, 0.021, 0.022, Vector3(0, -0.022, -0.51), worn, along_z)
	# фонарь сбоку и кольцевой целик
	_cyl(model, 0.017, 0.09, Vector3(-0.045, -0.02, -0.44), dark, along_z)
	_cyl(model, 0.021, 0.022, Vector3(-0.045, -0.02, -0.49), steel, along_z)
	_cyl(model, 0.016, 0.004, Vector3(-0.045, -0.02, -0.503), lens, along_z)
	_ring(model, 0.008, 0.012, Vector3(0, 0.062, 0.1), dark)
	# гравировка и насечка на прикладе
	for sx in [-1.0, 1.0]:
		_box(model, Vector3(0.002, 0.004, 0.16), Vector3(0.036 * sx, 0.024, 0.02), brass)
		_box(model, Vector3(0.002, 0.004, 0.16), Vector3(0.036 * sx, -0.03, 0.02), brass)
		for i in 5:
			_box(model, Vector3(0.002, 0.07, 0.004), Vector3(0.029 * sx, -0.07, 0.31 + i * 0.014), dark, 0.4)


## Гильза 12-го калибра: красный корпус и латунное дно.
func _shell_model(shell: Node3D) -> void:
	var red := _mat(Color(0.7, 0.08, 0.05), 0.0, 0.5)
	var brass := _mat(Color(0.85, 0.65, 0.25), 0.9, 0.3)
	_cyl(shell, 0.012, 0.045, Vector3.ZERO, red, Vector3(PI * 0.5, 0, 0))
	_cyl(shell, 0.013, 0.014, Vector3(0, 0, 0.028), brass, Vector3(PI * 0.5, 0, 0))


func _speed() -> float:
	return time_full / 2.6   # улучшение «Быстрые руки» ускоряет и эту зарядку


func start_reload() -> void:
	var before := reload_left
	super.start_reload()
	if before > 0.0 or reload_left <= 0.0:
		return
	shells_total = mini(mag_size - mag, reserve)
	shells_done = 0
	reload_time = (0.35 + shells_total * 0.45 + (0.6 if empty_reload else 0.3)) * _speed()
	reload_left = reload_time
	pump_pending = false


func try_shoot() -> bool:
	# пока в трубке есть патрон, выстрел прерывает зарядку
	if reload_left > 0.0 and mag > 0:
		reload_left = 0.0
	return super.try_shoot()


func _events() -> Array:
	return []


func _animate_reload(p: float) -> void:
	var z := Vector3.ZERO
	var sp := _speed()
	var t := p * reload_time / sp        # прошедшее время без учёта ускорения
	var intro := 0.35
	var step := 0.45
	var outro_at := intro + shells_total * step
	var home := Vector3(-0.02, -0.08, -0.27)
	var pouch := Vector3(-0.15, -0.36, 0.14)
	var load_rot := Vector3(0.3, 0.12, -0.75)
	var load_pos := Vector3(-0.06, 0.07, 0.03)
	hand_l.visible = true
	new_mag.visible = false

	if t < intro:
		rl_rot = _track(t, [[0.0, z], [intro, load_rot]])
		rl_pos = _track(t, [[0.0, z], [intro, load_pos]])
		hand_l.position = _track(t, [[0.0, home], [intro, pouch]])
		return

	if t < outro_at:
		var k := int((t - intro) / step)
		var u := (t - intro - k * step) / step
		rl_rot = load_rot
		rl_pos = load_pos
		var under := hand_mag + Vector3(-0.02, -0.07, 0.03)
		hand_l.position = _track(u, [[0.0, pouch], [0.5, under], [0.72, hand_mag + Vector3(0, 0.02, -0.03)], [0.82, hand_mag + Vector3(0, 0.0, -0.05)], [1.0, pouch]])
		new_mag.visible = u < 0.74
		if k >= shells_done and u >= 0.74 and shells_done < shells_total:
			shells_done += 1
			if reserve > 0 and mag < mag_size:
				mag += 1
				reserve -= 1
				ammo_changed.emit()
			_click(1.0 + randf() * 0.2)
			jolt += 0.45
		return

	var e := t - outro_at
	if empty_reload:
		# передёрнуть цевьё, чтобы дослать первый патрон
		var back := Vector3(0, 0, 0.09)
		rl_rot = _track(e, [[0.0, load_rot], [0.18, Vector3(0.12, 0.1, 0.15)], [0.45, Vector3(0.12, 0.1, 0.15)], [0.6, z]])
		rl_pos = _track(e, [[0.0, load_pos], [0.2, Vector3(-0.02, 0.02, 0.02)], [0.6, z]])
		hand_l.position = _track(e, [[0.0, pouch], [0.18, home], [0.3, home + back], [0.42, home], [0.6, home]])
		rl_slide = _track(e, [[0.18, z], [0.3, back], [0.42, z]]).z
		if ev_i == 0 and e >= 0.25:
			ev_i = 1
			_click(0.75)
			jolt += 0.6
		elif ev_i == 1 and e >= 0.4:
			ev_i = 2
			_click(1.0)
			jolt += 0.9
	else:
		rl_rot = _track(e, [[0.0, load_rot], [0.3, z]])
		rl_pos = _track(e, [[0.0, load_pos], [0.3, z]])
		hand_l.position = _track(e, [[0.0, pouch], [0.3, home]])
