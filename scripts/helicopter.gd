extends Node3D
## Спасательный вертолёт: прилетает, зависает над площадью с прожектором, садится и увозит игрока.
## Модель и шум винтов создаются кодом.

const MeshKit := preload("res://scripts/meshkit.gd")

var pad := Vector3.ZERO
var landed := false
var leaving := false
var progress := 0.0        # 0..1: задаёт story по времени обороны
var _shown := 0.0          # сглаженное значение progress
var _rotor: Node3D
var _tail_rotor: Node3D
var _blink: Array = []
var _spot: SpotLight3D
var _sound: AudioStreamPlayer3D
var _dust: CPUParticles3D
var _t := 0.0
var _leave_t := 0.0


func _ready() -> void:
	_build()
	visible = false
	rotation.y = PI * 0.5


func set_progress(v: float) -> void:
	progress = v


## Куда подойти, чтобы сесть в вертолёт.
func door_point() -> Vector3:
	return pad + Vector3(0.0, 0.0, -2.6)


func take_off() -> void:
	leaving = true
	landed = false
	_leave_t = 0.0


func _process(delta: float) -> void:
	_t += delta
	if leaving:
		_leave_t += delta
		var rise := _leave_t * _leave_t
		position = pad + Vector3(minf(rise * 0.35, 60.0), minf(rise * 0.75, 34.0) + _leave_t * 0.6, 0.0)
	else:
		_shown = move_toward(_shown, progress, delta * 0.12)
		# треть ожидания его только слышно, потом он подлетает, зависает и садится
		if _shown > 0.3:
			visible = true
			if not _sound.playing:
				_sound.play()
		var come := smoothstep(0.3, 0.75, _shown)
		var down := smoothstep(0.8, 1.0, _shown)
		var hover := pad + Vector3(0.0, 13.0, 0.0)
		var far := pad + Vector3(95.0, 34.0, 10.0)
		position = far.lerp(hover, come).lerp(pad, down)
		position.y += sin(_t * 1.7) * 0.25 * come * (1.0 - down)
		landed = _shown >= 0.999
	if not visible:
		return
	_rotor.rotation.y += delta * 26.0
	_tail_rotor.rotation.x += delta * 34.0
	var on := fmod(_t, 1.0) < 0.15
	for b in _blink:
		b.visible = on
	_spot.visible = not leaving
	_dust.emitting = position.y - pad.y < 9.0 and not leaving


func _build() -> void:
	var body_col := Color(0.82, 0.3, 0.07)
	var white := Color(0.9, 0.9, 0.88)
	var dark := Color(0.1, 0.11, 0.13)
	var k := MeshKit.new()
	k.ball(Vector3(0, 1.55, 0), Vector3(1.15, 1.05, 2.0), body_col, 16, 10)
	k.ball(Vector3(0, 1.7, -0.95), Vector3(0.98, 0.82, 1.2), Color(0.16, 0.27, 0.36), 14, 9)
	k.box(Vector3(0, 1.28, 0.2), Vector3(2.34, 0.22, 2.6), white, 0.08)
	# открытая боковая дверь
	for sx in [-1.0, 1.0]:
		k.box(Vector3(1.12 * sx, 1.45, 0.35), Vector3(0.06, 1.05, 1.15), dark, 0.02)
		k.box(Vector3(1.17 * sx, 1.45, 1.45), Vector3(0.05, 1.05, 0.95), body_col, 0.015)
		k.box(Vector3(1.2 * sx, 1.6, 1.45), Vector3(0.02, 0.35, 0.6), Color(0.16, 0.27, 0.36))
		# полозья
		k.tube(Vector3(0.95 * sx, 0.09, -1.45), Vector3(0.95 * sx, 0.09, 1.6), 0.08, 0.08, dark, 8)
		k.tube(Vector3(0.95 * sx, 0.09, -1.45), Vector3(0.95 * sx, 0.28, -1.85), 0.08, 0.07, dark, 8)
		for z in [-0.75, 0.9]:
			k.tube(Vector3(0.95 * sx, 0.09, z), Vector3(0.55 * sx, 0.75, z), 0.055, 0.055, dark, 6)
	k.tube(Vector3(0, 1.8, 1.5), Vector3(0, 2.1, 4.7), 0.46, 0.14, body_col, 10)
	k.box(Vector3(0, 2.55, 4.75), Vector3(0.09, 1.15, 0.55), body_col, 0.03)
	k.box(Vector3(0, 2.05, 4.1), Vector3(1.5, 0.07, 0.42), white, 0.02)
	k.tube(Vector3(0, 2.45, 0.1), Vector3(0, 2.95, 0.1), 0.2, 0.13, dark, 10)
	k.mottle(0.1)
	var mi := MeshInstance3D.new()
	mi.mesh = k.build(MeshKit.material(0.45, 0.15))
	add_child(mi)
	for sx in [-1.0, 1.0]:
		var label := Label3D.new()
		label.text = "СПАСАТЕЛИ  07"
		label.font_size = 64
		label.pixel_size = 0.24 / 64.0
		label.modulate = Color.WHITE
		label.position = Vector3(1.06 * sx, 0.93, -0.2)
		label.rotation.y = PI * 0.5 * sx
		label.double_sided = false
		add_child(label)

	_rotor = Node3D.new()
	_rotor.position = Vector3(0, 3.0, 0.1)
	add_child(_rotor)
	var blades := MeshKit.new()
	for i in 4:
		var basis := Basis(Vector3.UP, TAU * i / 4.0)
		blades.box(basis * Vector3(0, 0, 2.6), Vector3(0.26, 0.035, 4.9), dark, 0.01, basis)
		blades.box(basis * Vector3(0, 0, 4.8), Vector3(0.27, 0.04, 0.45), Color(0.95, 0.75, 0.1), 0.01, basis)
	var bm := MeshInstance3D.new()
	bm.mesh = blades.build()
	_rotor.add_child(bm)
	_tail_rotor = Node3D.new()
	_tail_rotor.position = Vector3(0.18, 2.45, 4.75)
	add_child(_tail_rotor)
	var tail := MeshKit.new()
	for i in 3:
		var basis := Basis(Vector3.RIGHT, TAU * i / 3.0)
		tail.box(basis * Vector3(0, 0.45, 0), Vector3(0.03, 0.85, 0.13), dark, 0.008, basis)
	var tm := MeshInstance3D.new()
	tm.mesh = tail.build()
	_tail_rotor.add_child(tm)

	for spec in [[Vector3(-1.18, 1.5, 0.0), Color(1.0, 0.1, 0.08)], [Vector3(1.18, 1.5, 0.0), Color(0.1, 1.0, 0.25)], [Vector3(0, 3.2, 4.75), Color(1.0, 0.95, 0.9)]]:
		var lamp := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.09
		sm.height = 0.18
		lamp.mesh = sm
		lamp.position = spec[0]
		lamp.material_override = MeshKit.glow_material(spec[1], 5.0)
		add_child(lamp)
		_blink.append(lamp)

	_spot = SpotLight3D.new()
	_spot.position = Vector3(0, 0.7, -1.2)
	_spot.rotation.x = -PI * 0.5
	_spot.spot_range = 24.0
	_spot.spot_angle = 30.0
	_spot.light_energy = 7.0
	_spot.light_color = Color(0.85, 0.92, 1.0)
	add_child(_spot)

	_dust = CPUParticles3D.new()
	var mote := BoxMesh.new()
	mote.size = Vector3(0.09, 0.05, 0.09)
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.6, 0.55, 0.45)
	mote.material = dm
	_dust.mesh = mote
	_dust.top_level = true
	_dust.amount = 70
	_dust.lifetime = 0.9
	_dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	_dust.emission_ring_axis = Vector3.UP
	_dust.emission_ring_radius = 3.4
	_dust.emission_ring_inner_radius = 1.6
	_dust.emission_ring_height = 0.1
	_dust.direction = Vector3.UP
	_dust.spread = 35.0
	_dust.initial_velocity_min = 0.6
	_dust.initial_velocity_max = 2.2
	_dust.radial_accel_min = 4.0
	_dust.radial_accel_max = 9.0
	_dust.gravity = Vector3(0, -1.5, 0)
	_dust.emitting = false
	add_child(_dust)
	_dust.global_position = pad + Vector3(0, 0.15, 0)

	_sound = AudioStreamPlayer3D.new()
	_sound.stream = _rotor_loop()
	_sound.unit_size = 22.0
	_sound.max_distance = 220.0
	add_child(_sound)


func _rotor_loop() -> AudioStreamWAV:
	var rate := 22050
	var count := rate
	var data := PackedByteArray()
	data.resize(count * 2)
	var low := 0.0
	for i in count:
		var t := float(i) / rate
		low = lerpf(low, randf_range(-1.0, 1.0), 0.09)
		var chop := pow(maxf(0.0, sin(TAU * 17.0 * t)), 3.0)
		var s := low * (0.35 + chop * 2.4) + sin(TAU * 51.0 * t) * chop * 0.25
		data.encode_s16(i * 2, int(clampf(s * 0.8, -1.0, 1.0) * 30000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = count
	return wav
