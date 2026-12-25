extends "res://scripts/weapon.gd"
## АКМ: мощные очереди, деревянные цевьё и приклад, изогнутый «рожок», открытый прицел.

func _init() -> void:
	title = "АКМ"
	damage = 32.0
	mag = 30
	mag_size = 30
	reserve = 60
	fire_interval = 0.13
	time_full = 2.7
	time_tactical = 2.2
	ammo_mult = 1.5
	kick = 1.15
	muzzle_z = -0.68
	hold_pos = Vector3(0.2, -0.23, -0.42)
	aim_pos = Vector3(0.0, -0.078, -0.36)
	mag_rest_y = -0.13
	mag_rest_z = -0.06
	hand_mag = Vector3(-0.005, -0.2, -0.05)
	hand_slide = Vector3(-0.07, 0.04, 0.09)


func _build_model() -> void:
	model = Node3D.new()
	model.position = hold_pos
	rig.add_child(model)
	var steel := _mat(Color(0.12, 0.12, 0.13), 0.85, 0.35)
	var worn := _mat(Color(0.3, 0.3, 0.32), 0.9, 0.3)
	var dark := _mat(Color(0.05, 0.05, 0.05), 0.5, 0.5)
	var wood := _mat(Color(0.48, 0.2, 0.07), 0.05, 0.4)
	var wood_d := _mat(Color(0.3, 0.12, 0.04), 0.05, 0.5)
	var glove := _mat(Color(0.09, 0.09, 0.09), 0.0, 0.85)
	var sleeve := _mat(Color(0.22, 0.26, 0.2), 0.0, 0.95)
	var along_z := Vector3(PI * 0.5, 0, 0)
	var along_x := Vector3(0, 0, PI * 0.5)

	# ствольная коробка, ребристая крышка, заклёпки
	_box(model, Vector3(0.062, 0.062, 0.31), Vector3(0, -0.008, 0.0), steel)
	_box(model, Vector3(0.056, 0.024, 0.24), Vector3(0, 0.032, 0.03), steel)
	for i in 5:
		_box(model, Vector3(0.058, 0.006, 0.008), Vector3(0, 0.046, -0.03 + i * 0.035), worn)
	for sx in [-1.0, 1.0]:
		for z in [-0.1, 0.03, 0.12]:
			_cyl(model, 0.004, 0.003, Vector3(0.032 * sx, -0.022, z), worn, along_x)
	# деревянное цевьё в два яруса и стальные кольца
	_box(model, Vector3(0.064, 0.05, 0.2), Vector3(0, -0.02, -0.255), wood)
	_box(model, Vector3(0.05, 0.032, 0.17), Vector3(0, 0.03, -0.245), wood)
	for i in 3:
		_box(model, Vector3(0.066, 0.008, 0.035), Vector3(0, -0.012, -0.32 + i * 0.065), wood_d)
	for z in [-0.155, -0.36]:
		_box(model, Vector3(0.07, 0.075, 0.016), Vector3(0, -0.005, z), steel)
	# ствол, газовая трубка, шомпол, косой дульный компенсатор
	_cyl(model, 0.011, 0.28, Vector3(0, -0.002, -0.49), steel, along_z)
	_cyl(model, 0.01, 0.12, Vector3(0, 0.03, -0.39), worn, along_z)
	_box(model, Vector3(0.022, 0.05, 0.03), Vector3(0, 0.016, -0.45), steel)
	_cyl(model, 0.004, 0.26, Vector3(0, -0.02, -0.48), worn, along_z)
	_cyl(model, 0.017, 0.045, Vector3(0, -0.002, -0.65), steel, along_z)
	_box(model, Vector3(0.026, 0.01, 0.025), Vector3(0, 0.012, -0.678), steel, -0.5)
	# мушка в кольце и целик
	_box(model, Vector3(0.018, 0.04, 0.025), Vector3(0, 0.022, -0.6), steel)
	_box(model, Vector3(0.005, 0.04, 0.005), Vector3(0, 0.058, -0.6), dark)
	for sx in [-1.0, 1.0]:
		_box(model, Vector3(0.005, 0.044, 0.014), Vector3(0.015 * sx, 0.058, -0.6), steel)
	_box(model, Vector3(0.036, 0.024, 0.06), Vector3(0, 0.052, -0.13), steel)
	for sx in [-1.0, 1.0]:
		_box(model, Vector3(0.012, 0.016, 0.01), Vector3(0.011 * sx, 0.07, -0.11), dark)
	# переводчик огня и спусковая скоба
	_box(model, Vector3(0.005, 0.012, 0.11), Vector3(0.035, -0.012, 0.07), worn, -0.18)
	_box(model, Vector3(0.012, 0.008, 0.085), Vector3(0, -0.075, 0.05), steel)
	_box(model, Vector3(0.012, 0.03, 0.008), Vector3(0, -0.06, 0.008), steel)
	# рукоять и приклад из дерева
	_box(model, Vector3(0.04, 0.11, 0.048), Vector3(0, -0.085, 0.12), wood_d, -0.4)
	_box(model, Vector3(0.046, 0.065, 0.14), Vector3(0, -0.025, 0.22), wood, 0.14)
	_box(model, Vector3(0.048, 0.095, 0.12), Vector3(0, -0.047, 0.33), wood, 0.1)
	_box(model, Vector3(0.052, 0.11, 0.014), Vector3(0, -0.055, 0.396), steel, 0.1)
	_cyl(model, 0.008, 0.052, Vector3(0, -0.075, 0.3), worn, along_x)

	trigger = Node3D.new()
	trigger.position = Vector3(0, -0.04, 0.055)
	model.add_child(trigger)
	_box(trigger, Vector3(0.01, 0.028, 0.008), Vector3(0, -0.012, 0), dark)
	hammer = Node3D.new()
	model.add_child(hammer)

	# рукоятка затворной рамы и окно выброса гильз
	slide = Node3D.new()
	model.add_child(slide)
	_box(slide, Vector3(0.042, 0.012, 0.018), Vector3(0.048, 0.016, 0.04), worn)
	_box(slide, Vector3(0.004, 0.022, 0.085), Vector3(0.033, 0.016, -0.005), worn)

	mag_node = Node3D.new()
	mag_node.position = Vector3(0, mag_rest_y, mag_rest_z)
	model.add_child(mag_node)
	_akm_mag(mag_node, steel, worn)

	# руки
	_box(model, Vector3(0.072, 0.07, 0.075), Vector3(0.004, -0.095, 0.135), glove, -0.4)
	_box(model, Vector3(0.08, 0.08, 0.36), Vector3(0.05, -0.17, 0.34), sleeve, 0.4)
	support = Node3D.new()
	model.add_child(support)
	_box(support, Vector3(0.085, 0.035, 0.08), Vector3(-0.005, -0.06, -0.27), glove)
	for k in 4:
		_box(support, Vector3(0.018, 0.055, 0.016), Vector3(0.042, -0.03, -0.3 + k * 0.02), glove)
	_box(support, Vector3(0.075, 0.075, 0.4), Vector3(-0.12, -0.15, -0.1), sleeve, 0.4)

	_akm_details(steel, worn, dark, wood_d)
	_decorate_grip_hand(glove)

	_build_reload_hand(glove, sleeve)
	new_mag.rotation.x = 0.0
	_decorate_reload_hand(glove, _mat(Color(0.78, 0.58, 0.46), 0.0, 0.9), sleeve)
	_akm_mag(new_mag, steel, worn)
	_build_effects()
	_build_flash()


## Изогнутый магазин из четырёх сегментов с рёбрами жёсткости.
func _akm_mag(parent: Node3D, steel: Material, worn: Material) -> void:
	for i in 4:
		var y := 0.04 - i * 0.042
		var z := -0.006 * i * i
		var tilt := 0.17 * i
		_box(parent, Vector3(0.034, 0.048, 0.064), Vector3(0, y, z), steel, tilt)
		_box(parent, Vector3(0.037, 0.048, 0.008), Vector3(0, y, z), worn, tilt)
	_box(parent, Vector3(0.042, 0.012, 0.07), Vector3(0, -0.11, -0.066), worn, 0.55)
	# патроны сверху и штамповка по бокам
	var brass := _mat(Color(0.82, 0.62, 0.22), 0.9, 0.3)
	var copper := _mat(Color(0.7, 0.36, 0.16), 0.8, 0.35)
	_cyl(parent, 0.008, 0.04, Vector3(0, 0.07, 0.004), brass, Vector3(PI * 0.5, 0, 0))
	_cyl(parent, 0.005, 0.016, Vector3(0, 0.07, -0.024), copper, Vector3(PI * 0.5, 0, 0))
	for sx in [-1.0, 1.0]:
		for i in 3:
			_box(parent, Vector3(0.003, 0.1, 0.004), Vector3(0.0185 * sx, -0.025, -0.038 + i * 0.022), worn, 0.3)


func _akm_details(steel: Material, worn: Material, dark: Material, wood_d: Material) -> void:
	var brass := _mat(Color(0.82, 0.62, 0.22), 0.9, 0.3)
	var tape := _mat(Color(0.2, 0.22, 0.14), 0.0, 0.95)
	var red := _mat(Color(0.7, 0.08, 0.05), 0.2, 0.5)
	var dot := _glow(Color(0.35, 1.0, 0.4), 2.0)
	var along_z := Vector3(PI * 0.5, 0, 0)
	var along_x := Vector3(0, 0, PI * 0.5)
	# волокна дерева на прикладе и цевье
	for sx in [-1.0, 1.0]:
		for i in 4:
			_box(model, Vector3(0.002, 0.002, randf_range(0.06, 0.12)), Vector3(0.025 * sx, -0.075 + i * 0.016, 0.33), wood_d, 0.1)
		for i in 3:
			_box(model, Vector3(0.002, 0.002, randf_range(0.1, 0.17)), Vector3(0.033 * sx, -0.034 + i * 0.012, -0.255), wood_d)
		# отверстия газовой трубки
		for i in 3:
			_cyl(model, 0.005, 0.003, Vector3(0.026 * sx, 0.032, -0.3 + i * 0.045), dark, along_x)
	# изолента на прикладе
	for i in 3:
		_box(model, Vector3(0.054, 0.1, 0.012), Vector3(0, -0.048, 0.3 + i * 0.015), tape, 0.1)
	# звезда и номер на коробке, кнопка крышки, штык-упор, резьба ствола
	_box(model, Vector3(0.002, 0.012, 0.012), Vector3(-0.0325, -0.002, -0.07), red, 0.78)
	for i in 4:
		_box(model, Vector3(0.002, 0.008, 0.006), Vector3(-0.0325, -0.004, -0.035 + i * 0.01), worn)
	_box(model, Vector3(0.022, 0.016, 0.014), Vector3(0, 0.036, 0.158), worn)
	_box(model, Vector3(0.012, 0.014, 0.03), Vector3(0, -0.022, -0.585), steel)
	for i in 3:
		_cyl(model, 0.0135, 0.004, Vector3(0, -0.002, -0.618 - i * 0.008), worn, along_z)
	# патронник в окне выброса, точки на прицеле
	_cyl(model, 0.006, 0.04, Vector3(0.028, 0.016, -0.02), brass, along_z)
	_box(model, Vector3(0.004, 0.004, 0.003), Vector3(0, 0.08, -0.596), dot)
	for sx in [-1.0, 1.0]:
		_box(model, Vector3(0.004, 0.004, 0.003), Vector3(0.011 * sx, 0.07, -0.102), dot)
	# антабки и брезентовый ремень
	_ring(model, 0.008, 0.012, Vector3(-0.04, -0.02, -0.36), worn, along_x)
	_ring(model, 0.008, 0.012, Vector3(-0.03, -0.085, 0.33), worn, along_x)
	_box(model, Vector3(0.006, 0.022, 0.38), Vector3(-0.044, -0.08, -0.2), tape, 0.2)
	_box(model, Vector3(0.006, 0.022, 0.36), Vector3(-0.04, -0.12, 0.16), tape, -0.25)


func _events() -> Array:
	var list := [[0.17, 0.7, 0.3], [0.34, 0.65, 0.4], [0.6, 0.85, 0.3], [0.67, 1.1, 0.9]]
	if empty_reload:
		list.append_array([[0.86, 1.25, 0.4], [0.89, 1.05, 1.1]])
	return list


## АКМ: рожок выщёлкивается вперёд и отбрасывается, новый цепляется зацепом и «защёлкивается»,
## затем оружие заваливается и передёргивается затворная рама.
func _animate_reload(p: float) -> void:
	var z := Vector3.ZERO
	var home := Vector3(-0.02, -0.075, -0.27)
	var tilt := Vector3(0.2, 0.16, -0.4)
	var side := Vector3(0.08, 0.12, 0.6)
	var rot_keys := [[0.0, z], [0.12, tilt], [0.2, tilt + Vector3(0.1, -0.08, -0.1)], [0.32, tilt], [0.6, tilt], [0.68, tilt + Vector3(0.12, 0, 0.08)]]
	if empty_reload:
		rot_keys.append_array([[0.78, side], [0.9, side + Vector3(0.05, 0, 0.05)], [1.0, z]])
	else:
		rot_keys.append_array([[0.82, Vector3(0.02, 0.2, 0.25)], [1.0, z]])
	rl_rot = _track(p, rot_keys)
	rl_pos = _track(p, [[0.0, z], [0.12, Vector3(-0.05, 0.06, 0.03)], [0.68, Vector3(-0.05, 0.06, 0.03)], [0.9, Vector3(-0.07, 0.03, 0.02)], [1.0, z]])

	var rocked := hand_mag + Vector3(0, -0.015, -0.065)
	var keys := [[0.0, home], [0.14, hand_mag], [0.22, rocked], [0.3, rocked + Vector3(-0.04, -0.09, -0.02)], [0.36, rocked + Vector3(-0.2, -0.16, 0.0)], [0.43, hand_off], [0.55, rocked + Vector3(-0.01, -0.08, -0.03)], [0.6, rocked], [0.67, hand_mag]]
	if empty_reload:
		var handle := Vector3(0.075, 0.03, 0.045)
		keys.append_array([[0.74, hand_mag + Vector3(-0.08, -0.04, 0)], [0.81, handle], [0.86, handle + Vector3(0, 0, 0.085)], [0.89, handle + Vector3(0.04, 0.02, 0.085)], [1.0, home]])
		if p >= 0.81 and p < 0.89:
			rl_slide = 0.08 * _ease(_seg(p, 0.81, 0.86))
		hand_l.rotation = _track(p, [[0.7, z], [0.8, Vector3(0, 0, -1.6)], [0.89, Vector3(0, 0, -1.6)], [1.0, z]])
	else:
		keys.append_array([[0.73, hand_mag], [0.96, home]])
	hand_l.position = _track(p, keys)
	hand_l.visible = true

	# старый рожок поворачивается вперёд и уходит вместе с рукой
	var swing := 0.6 * _ease(_seg(p, 0.14, 0.22))
	if p < 0.36:
		mag_node.rotation.x = swing
		mag_node.position.z -= 0.05 * _ease(_seg(p, 0.14, 0.22))
		if p > 0.22:
			mag_node.position += hand_l.position - rocked
	elif p < 0.67:
		mag_node.position += Vector3(-0.2, -0.16, 0.0)   # отсюда старый рожок полетит вниз
		mag_node.rotation.x = swing
		_drop_mag_once()
		mag_node.visible = false
	new_mag.visible = p > 0.43 and p < 0.67
	new_mag.rotation.x = 0.6 * (1.0 - _ease(_seg(p, 0.6, 0.67)))
