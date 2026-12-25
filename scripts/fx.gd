extends Node3D
## Эффекты: брызги крови и звуки зомби. Всё генерируется кодом, пулы фиксированного размера.

const RATE := 22050

var player
var spawner
var bursts: Array = []
var voices: Array = []
var growls: Array = []
var burst_i := 0
var voice_i := 0
var growl_t := 2.0
var ash: CPUParticles3D
var gore: CPUParticles3D
var mist: CPUParticles3D
var dig_sound: AudioStreamWAV
var dig_players: Array = []
var dig_i := 0
var boom_players: Array = []
var boom_i := 0
var boom_sound: AudioStreamWAV


func _ready() -> void:
	add_to_group("fx")
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.02, 0.02)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var drop := BoxMesh.new()
	drop.size = Vector3(0.05, 0.05, 0.05)
	drop.material = mat
	for i in 10:
		var p := CPUParticles3D.new()
		p.mesh = drop
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 1.0
		p.amount = 18
		p.lifetime = 0.55
		p.direction = Vector3.UP
		p.spread = 75.0
		p.initial_velocity_min = 1.0
		p.initial_velocity_max = 3.5
		p.gravity = Vector3(0, -9.8, 0)
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.6
		add_child(p)
		bursts.append(p)
	var flake := StandardMaterial3D.new()
	flake.albedo_color = Color(0.75, 0.6, 0.4)
	flake.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var bit := BoxMesh.new()
	bit.size = Vector3(0.035, 0.006, 0.025)
	bit.material = flake
	ash = CPUParticles3D.new()
	ash.mesh = bit
	ash.amount = 70
	ash.lifetime = 7.0
	ash.preprocess = 7.0
	ash.local_coords = false
	ash.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	ash.emission_box_extents = Vector3(14.0, 2.5, 14.0)
	ash.direction = Vector3(1, 0, 0.3)
	ash.spread = 35.0
	ash.initial_velocity_min = 0.3
	ash.initial_velocity_max = 1.1
	ash.gravity = Vector3(0, -0.12, 0)
	ash.scale_amount_min = 0.5
	ash.scale_amount_max = 1.8
	add_child(ash)
	for i in 4:
		var v := AudioStreamPlayer3D.new()
		v.unit_size = 6.0
		v.max_distance = 40.0
		add_child(v)
		voices.append(v)
	for i in 4:
		growls.append(_growl(randf_range(0.6, 1.1), randf_range(65.0, 110.0)))
	for i in 3:
		var d := AudioStreamPlayer3D.new()
		d.unit_size = 7.0
		d.max_distance = 45.0
		add_child(d)
		dig_players.append(d)
	dig_sound = _rumble(1.8)
	for i in 3:
		var bp := AudioStreamPlayer3D.new()
		bp.unit_size = 14.0
		bp.max_distance = 90.0
		add_child(bp)
		boom_players.append(bp)
	boom_sound = _rumble(1.6)

	# разлетающиеся куски и кровавое облако при выстреле в голову
	var meat := StandardMaterial3D.new()
	meat.albedo_color = Color(0.36, 0.04, 0.04)
	var chunk := BoxMesh.new()
	chunk.size = Vector3(0.07, 0.05, 0.06)
	chunk.material = meat
	gore = CPUParticles3D.new()
	gore.mesh = chunk
	gore.emitting = false
	gore.one_shot = true
	gore.explosiveness = 1.0
	gore.amount = 26
	gore.lifetime = 0.9
	gore.direction = Vector3.UP
	gore.spread = 80.0
	gore.initial_velocity_min = 1.5
	gore.initial_velocity_max = 4.5
	gore.gravity = Vector3(0, -12.0, 0)
	gore.scale_amount_min = 0.5
	gore.scale_amount_max = 1.7
	add_child(gore)
	var haze := StandardMaterial3D.new()
	haze.albedo_color = Color(0.4, 0.02, 0.02, 0.35)
	haze.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	haze.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var puff := SphereMesh.new()
	puff.radius = 0.1
	puff.height = 0.2
	puff.radial_segments = 8
	puff.rings = 4
	puff.material = haze
	mist = CPUParticles3D.new()
	mist.mesh = puff
	mist.emitting = false
	mist.one_shot = true
	mist.explosiveness = 1.0
	mist.amount = 10
	mist.lifetime = 0.45
	mist.spread = 180.0
	mist.initial_velocity_min = 0.3
	mist.initial_velocity_max = 1.4
	mist.gravity = Vector3.ZERO
	add_child(mist)


func blood(pos: Vector3, big: bool) -> void:
	var p: CPUParticles3D = bursts[burst_i]
	burst_i = (burst_i + 1) % bursts.size()
	p.global_position = pos
	p.scale_amount_max = 2.6 if big else 1.6
	p.restart()


## Взрыв гранаты или бочки: низкий удар, слышен издалека.
func boom(pos: Vector3) -> void:
	var b: AudioStreamPlayer3D = boom_players[boom_i]
	boom_i = (boom_i + 1) % boom_players.size()
	b.global_position = pos
	b.stream = boom_sound
	b.pitch_scale = randf_range(0.8, 0.95)
	b.play()


func headburst(pos: Vector3) -> void:
	gore.global_position = pos
	gore.restart()
	mist.global_position = pos
	mist.restart()


## Гул и хруст земли, из которой лезет зомби.
func dig(pos: Vector3) -> void:
	var d: AudioStreamPlayer3D = dig_players[dig_i]
	dig_i = (dig_i + 1) % dig_players.size()
	d.global_position = pos + Vector3(0, 0.3, 0)
	d.stream = dig_sound
	d.pitch_scale = randf_range(0.85, 1.15)
	d.play()


func _rumble(length: float) -> AudioStreamWAV:
	var count := int(RATE * length)
	var data := PackedByteArray()
	data.resize(count * 2)
	var low := 0.0
	var crack := 0.0
	for i in count:
		var t := float(i) / RATE
		var env := minf(1.0, t * 8.0) * (1.0 - float(i) / count)
		low = lerpf(low, randf_range(-1.0, 1.0), 0.03)
		if randf() < 0.0016:
			crack = randf_range(0.5, 1.0)
		crack *= 0.992
		var s := (low * 3.2 + crack * randf_range(-1.0, 1.0)) * env
		data.encode_s16(i * 2, int(clampf(s * 0.7, -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav


func voice(pos: Vector3, pitch: float) -> void:
	var v: AudioStreamPlayer3D = voices[voice_i]
	voice_i = (voice_i + 1) % voices.size()
	v.global_position = pos + Vector3(0, 1.5, 0)
	v.stream = growls[randi() % growls.size()]
	v.pitch_scale = pitch * randf_range(0.9, 1.1)
	v.play()


func _process(delta: float) -> void:
	if spawner == null or player == null:
		return
	ash.global_position = player.global_position + Vector3(0, 2.8, 0)
	growl_t -= delta
	if growl_t > 0.0:
		return
	growl_t = randf_range(0.9, 2.4)
	var near: Array = []
	for z in spawner.pool:
		if z.active and z.global_position.distance_to(player.global_position) < 35.0:
			near.append(z)
	if near.is_empty():
		return
	var zombie = near[randi() % near.size()]
	var pitch := 1.0
	if zombie.kind == "runner":
		pitch = 1.4
	elif zombie.kind == "bloater" or zombie.kind == "mutant":
		pitch = 0.7
	voice(zombie.global_position, pitch)


## Хриплое рычание: пилообразный тон с дрожью и шумом.
func _growl(length: float, freq: float) -> AudioStreamWAV:
	var count := int(RATE * length)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	var noise := 0.0
	for i in count:
		var t := float(i) / RATE
		var env := sin(PI * float(i) / count)
		phase += freq * (1.0 + 0.15 * sin(t * 23.0)) / RATE
		noise = lerpf(noise, randf_range(-1.0, 1.0), 0.18)
		var saw := fmod(phase, 1.0) * 2.0 - 1.0
		var s := (saw * 0.55 + noise * 0.9) * env * (0.7 + 0.3 * sin(t * 41.0))
		data.encode_s16(i * 2, int(clampf(s * 0.6, -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav
