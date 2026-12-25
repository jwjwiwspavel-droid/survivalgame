extends "res://scripts/weapon.gd"
## Автомат: быстрый огонь очередями, магазин на 30, цевьё, приклад, коллиматор.
## Использует анимации базового оружия: slide — затворная рукоять, mag_node — изогнутый магазин.

func _init() -> void:
	title = "АВТОМАТ"
	damage = 20.0
	mag = 30
	mag_size = 30
	reserve = 90
	fire_interval = 0.1
	time_full = 2.4
	time_tactical = 1.9
	ammo_mult = 2.0
	kick = 0.55
	muzzle_z = -0.6
	hold_pos = Vector3(0.2, -0.24, -0.42)
	aim_pos = Vector3(0.0, -0.125, -0.38)
	mag_rest_y = -0.14
	mag_rest_z = -0.05
	hand_mag = Vector3(-0.005, -0.205, -0.04)
	hand_slide = Vector3(-0.07, 0.05, 0.08)


func _build_model() -> void:
	model = Node3D.new()
	model.position = hold_pos
	rig.add_child(model)
	var steel := _mat(Color(0.13, 0.13, 0.15), 0.8, 0.35)
	var dark := _mat(Color(0.05, 0.05, 0.06), 0.5, 0.5)
	var poly := _mat(Color(0.16, 0.17, 0.12), 0.1, 0.75)
	var glove := _mat(Color(0.09, 0.09, 0.09), 0.0, 0.85)
	var sleeve := _mat(Color(0.22, 0.26, 0.2), 0.0, 0.95)
	var along_z := Vector3(PI * 0.5, 0, 0)

	# ствольная коробка, крышка, планка
	_box(model, Vector3(0.065, 0.075, 0.3), Vector3(0, -0.005, 0), steel)
	_box(model, Vector3(0.05, 0.018, 0.34), Vector3(0, 0.04, -0.03), dark)
	for i in 12:
		_box(model, Vector3(0.03, 0.006, 0.009), Vector3(0, 0.052, -0.19 + i * 0.027), steel)
	# цевьё с прорезями, ствол, дульный тормоз, газовая трубка
	_box(model, Vector3(0.07, 0.065, 0.22), Vector3(0, -0.01, -0.26), poly)
	for i in 4:
		_box(model, Vector3(0.074, 0.014, 0.025), Vector3(0, -0.012, -0.34 + i * 0.05), dark)
	_cyl(model, 0.013, 0.22, Vector3(0, 0.0, -0.46), steel, along_z)
	_cyl(model, 0.009, 0.14, Vector3(0, 0.03, -0.4), dark, along_z)
	_cyl(model, 0.021, 0.055, Vector3(0, 0.0, -0.575), dark, along_z)
	_box(model, Vector3(0.012, 0.055, 0.014), Vector3(0, 0.035, -0.52), dark)
	# коллиматор со светящейся точкой
	_box(model, Vector3(0.045, 0.012, 0.06), Vector3(0, 0.062, 0.02), dark)
	for sx in [-1.0, 1.0]:
		_box(model, Vector3(0.006, 0.04, 0.045), Vector3(0.022 * sx, 0.09, 0.02), dark)
	_box(model, Vector3(0.05, 0.006, 0.045), Vector3(0, 0.112, 0.02), dark)
	var dot := _mat(Color(1.0, 0.1, 0.05))
	dot.emission_enabled = true
	dot.emission = Color(1.0, 0.1, 0.05)
	dot.emission_energy_multiplier = 3.0
	_box(model, Vector3(0.004, 0.004, 0.002), Vector3(0, 0.09, 0.0), dot)
	# приклад и рукоять
	_cyl(model, 0.016, 0.14, Vector3(0, -0.005, 0.21), dark, along_z)
	_box(model, Vector3(0.045, 0.085, 0.09), Vector3(0, -0.025, 0.3), poly)
	_box(model, Vector3(0.05, 0.11, 0.018), Vector3(0, -0.03, 0.352), dark)
	_box(model, Vector3(0.045, 0.11, 0.05), Vector3(0, -0.09, 0.12), poly, -0.35)
	_box(model, Vector3(0.012, 0.01, 0.08), Vector3(0, -0.07, 0.055), dark)

	trigger = Node3D.new()
	trigger.position = Vector3(0, -0.045, 0.06)
	model.add_child(trigger)
	_box(trigger, Vector3(0.01, 0.028, 0.008), Vector3(0, -0.012, 0), dark)
	hammer = Node3D.new()
	model.add_child(hammer)

	slide = Node3D.new()
	model.add_child(slide)
	_box(slide, Vector3(0.045, 0.014, 0.022), Vector3(0.045, 0.02, 0.06), steel)
	_box(slide, Vector3(0.004, 0.028, 0.08), Vector3(0.034, 0.015, -0.01), dark)

	mag_node = Node3D.new()
	mag_node.position = Vector3(0, mag_rest_y, mag_rest_z)
	model.add_child(mag_node)
	_rifle_mag(mag_node, dark, steel)

	# переводчик огня, ручка заряжания, прицельная планка и пламегаситель с прорезями
	_box(model, Vector3(0.012, 0.02, 0.03), Vector3(-0.036, -0.03, 0.02), dark)
	_box(model, Vector3(0.02, 0.012, 0.03), Vector3(0.0, 0.06, -0.55), dark)
	for i in 3:
		_box(model, Vector3(0.026, 0.006, 0.006), Vector3(0, 0.0, -0.6 - i * 0.01), steel)
	# приклад: резиновая накладка и ремённое крепление
	_box(model, Vector3(0.042, 0.09, 0.012), Vector3(0, -0.025, 0.376), dark)
	_cyl(model, 0.005, 0.03, Vector3(0.04, -0.05, 0.25), steel, along_z)
	# правая рука
	_box(model, Vector3(0.072, 0.07, 0.075), Vector3(0.004, -0.095, 0.135), glove, -0.35)
	_box(model, Vector3(0.08, 0.08, 0.36), Vector3(0.05, -0.17, 0.34), sleeve, 0.4)
	# левая рука на цевье
	support = Node3D.new()
	model.add_child(support)
	_box(support, Vector3(0.085, 0.035, 0.08), Vector3(-0.005, -0.06, -0.27), glove)
	for k in 4:
		_box(support, Vector3(0.018, 0.055, 0.016), Vector3(0.042, -0.03, -0.3 + k * 0.02), glove)
	_box(support, Vector3(0.075, 0.075, 0.4), Vector3(-0.12, -0.15, -0.1), sleeve, 0.4)

	_rifle_details(steel, dark, poly)
	_decorate_grip_hand(glove)

	_build_reload_hand(glove, sleeve)
	new_mag.rotation.x = 0.0
	_decorate_reload_hand(glove, _mat(Color(0.78, 0.58, 0.46), 0.0, 0.9), sleeve)
	_rifle_mag(new_mag, dark, steel)
	_build_effects()
	_build_flash()


func _rifle_mag(parent: Node3D, dark: Material, steel: Material) -> void:
	_box(parent, Vector3(0.036, 0.08, 0.065), Vector3(0, 0.015, 0), dark)
	_box(parent, Vector3(0.036, 0.075, 0.065), Vector3(0, -0.055, -0.014), dark, 0.35)
	_box(parent, Vector3(0.042, 0.012, 0.075), Vector3(0, -0.093, -0.028), steel, 0.35)
	# окошко с патронами и рёбра жёсткости
	var brass := _mat(Color(0.82, 0.62, 0.22), 0.9, 0.3)
	for sx in [-1.0, 1.0]:
		for i in 5:
			_box(parent, Vector3(0.002, 0.008, 0.024), Vector3(0.019 * sx, 0.035 - i * 0.017, -0.002 - i * 0.002), brass, 0.12)
		_box(parent, Vector3(0.003, 0.14, 0.006), Vector3(0.019 * sx, -0.015, 0.02), steel, 0.14)
	_cyl(parent, 0.007, 0.03, Vector3(0, 0.062, 0.0), brass, Vector3(PI * 0.5, 0, 0))


func _rifle_details(steel: Material, dark: Material, poly: Material) -> void:
	var worn := _mat(Color(0.42, 0.43, 0.46), 0.9, 0.3)
	var red := _glow(Color(1.0, 0.1, 0.05), 3.0)
	var lens := _glow(Color(0.2, 0.5, 0.9), 0.6)
	var along_z := Vector3(PI * 0.5, 0, 0)
	var along_x := Vector3(0, 0, PI * 0.5)
	# окно выброса с открытой крышкой, досылатель, кнопки
	_box(model, Vector3(0.004, 0.028, 0.075), Vector3(0.0345, 0.0, -0.035), dark)
	_box(model, Vector3(0.004, 0.022, 0.08), Vector3(0.04, -0.028, -0.035), steel)
	_cyl(model, 0.008, 0.022, Vector3(0.038, 0.012, 0.11), worn, along_x)
	_box(model, Vector3(0.006, 0.035, 0.018), Vector3(-0.036, -0.005, -0.01), worn)
	_cyl(model, 0.007, 0.006, Vector3(0.035, -0.03, 0.01), worn, along_x)
	for z in [-0.11, 0.0, 0.1]:
		_cyl(model, 0.004, 0.072, Vector3(0, -0.025, z), worn, along_x)
	# боковые планки на цевье
	for sx in [-1.0, 1.0]:
		_box(model, Vector3(0.006, 0.02, 0.2), Vector3(0.038 * sx, 0.014, -0.26), dark)
		for i in 9:
			_box(model, Vector3(0.009, 0.022, 0.008), Vector3(0.039 * sx, 0.014, -0.35 + i * 0.023), steel)
	# лазерный целеуказатель и фонарь справа
	_box(model, Vector3(0.026, 0.03, 0.085), Vector3(0.055, 0.015, -0.31), dark)
	_cyl(model, 0.007, 0.006, Vector3(0.05, 0.02, -0.355), red, along_z)
	_cyl(model, 0.009, 0.006, Vector3(0.062, 0.008, -0.355), lens, along_z)
	_box(model, Vector3(0.012, 0.006, 0.02), Vector3(0.055, 0.033, -0.3), worn)
	# кольцо и перекрестие коллиматора, линза
	_ring(model, 0.014, 0.017, Vector3(0, 0.09, 0.0), dark)
	_box(model, Vector3(0.012, 0.0012, 0.001), Vector3(0, 0.09, 0.0), red)
	for sx in [-1.0, 1.0]:
		_cyl(model, 0.008, 0.008, Vector3(0.028 * sx, 0.078, 0.025), worn, along_x)
	# антабки и ремень
	_ring(model, 0.008, 0.012, Vector3(-0.04, -0.03, -0.35), worn, along_x)
	_ring(model, 0.008, 0.012, Vector3(-0.028, -0.06, 0.32), worn, along_x)
	_box(model, Vector3(0.006, 0.02, 0.36), Vector3(-0.043, -0.085, -0.2), poly, 0.22)
	_box(model, Vector3(0.006, 0.02, 0.34), Vector3(-0.038, -0.11, 0.17), poly, -0.28)


func _events() -> Array:
	var list := [[0.17, 0.75, 0.2], [0.58, 0.95, 0.5], [0.66, 1.15, 0.8]]
	if empty_reload:
		list.append_array([[0.8, 1.45, 0.9]])
	return list


## Быстрая перезарядка: магазин выпадает сам, новый вставляется и добивается, удар по затворной задержке.
func _animate_reload(p: float) -> void:
	var z := Vector3.ZERO
	var home := Vector3(-0.02, -0.075, -0.27)
	var tilt := Vector3(0.24, 0.18, -0.52)
	rl_rot = _track(p, [[0.0, z], [0.13, tilt], [0.56, tilt], [0.66, tilt + Vector3(0.08, 0, 0.1)], [0.76, Vector3(0.05, 0.28, -0.22)], [0.86, Vector3(0.02, 0.22, -0.1)], [1.0, z]])
	rl_pos = _track(p, [[0.0, z], [0.13, Vector3(-0.05, 0.05, 0.04)], [0.66, Vector3(-0.05, 0.05, 0.04)], [1.0, z]])

	if p >= 0.17 and p < 0.58:
		_drop_mag_once()
		mag_node.visible = false

	var keys := [[0.0, home], [0.14, hand_mag + Vector3(-0.04, 0.02, 0.02)], [0.19, hand_mag + Vector3(-0.05, 0.02, 0.02)], [0.34, hand_off], [0.5, hand_mag + Vector3(-0.02, -0.13, 0.01)], [0.56, hand_mag + Vector3(0, -0.035, 0)], [0.59, hand_mag], [0.63, hand_mag + Vector3(0, -0.05, 0)], [0.66, hand_mag + Vector3(0, 0.014, 0)]]
	if empty_reload:
		var catch_at := Vector3(-0.07, -0.02, -0.01)
		keys.append_array([[0.77, catch_at + Vector3(-0.04, 0, 0)], [0.8, catch_at + Vector3(0.012, 0, 0)], [0.85, catch_at + Vector3(-0.03, 0, 0)], [0.98, home]])
		rl_slide = 0.05 if p < 0.8 else 0.0
	else:
		# подёргать магазин: крепко ли встал
		keys.append_array([[0.72, hand_mag + Vector3(0, -0.025, 0)], [0.76, hand_mag], [0.96, home]])
	hand_l.position = _track(p, keys)
	hand_l.visible = true
	new_mag.visible = p > 0.34 and p < 0.59
