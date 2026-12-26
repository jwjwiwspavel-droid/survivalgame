extends Node3D
## Эффекты: брызги крови и звуки зомби. Всё генерируется кодом, пулы фиксированного размера.

const RATE := 22050
const SettingsScript := preload("res://scripts/settings.gd")
const MeshKit := preload("res://scripts/meshkit.gd")
const Body := preload("res://scripts/zombie_body.gd")
# сколько оторванных кусков и пятен крови лежит одновременно: по качеству графики
const GIB_LIMIT := [0, 8, 16]
const SPLAT_LIMIT := [10, 24, 40]
const GIB_LIFE := 10.0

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
var gibs: Array = []
var gib_i := 0
var splats: Array = []
var splat_i := 0
var splat_meshes: Array = []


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


func blood(pos: Vector3, big: bool, dir: Vector3 = Vector3.ZERO) -> void:
	var p: CPUParticles3D = bursts[burst_i]
	burst_i = (burst_i + 1) % bursts.size()
	p.global_position = pos
	p.scale_amount_max = 2.6 if big else 1.6
	# брызги летят по ходу пули
	p.direction = (dir + Vector3(0, 0.45, 0)).normalized() if dir != Vector3.ZERO else Vector3.UP
	p.spread = 40.0 if dir != Vector3.ZERO else 75.0
	p.restart()
	if dir != Vector3.ZERO and randf() < (0.7 if big else 0.3):
		var flat := Vector3(dir.x, 0.0, dir.z) * randf_range(0.4, 1.7)
		splat(pos + flat, randf_range(0.18, 0.4) * (1.5 if big else 1.0))


## Пятно крови на земле. Старые пятна переиспользуются.
func splat(pos: Vector3, size: float) -> void:
	var limit: int = SPLAT_LIMIT[SettingsScript.quality]
	if splat_meshes.is_empty():
		_make_splat_meshes()
	var mi: MeshInstance3D
	if splats.size() < limit:
		mi = MeshInstance3D.new()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 60.0
		add_child(mi)
		splats.append(mi)
	else:
		splat_i = (splat_i + 1) % splats.size()
		mi = splats[splat_i]
	mi.mesh = splat_meshes[randi() % splat_meshes.size()]
	# чуть разная высота, чтобы пятна не мерцали друг на друге
	mi.global_position = Vector3(pos.x, Body.ground_height(pos) + 0.004 + randf() * 0.006, pos.z)
	mi.rotation.y = randf() * TAU
	mi.scale = Vector3(size, 1.0, size)


func _make_splat_meshes() -> void:
	var col := Color(0.24, 0.0, 0.01)
	for v in 4:
		var k := MeshKit.new()
		var pts := []
		for i in 14:
			var a := TAU * float(i) / 14.0
			var r := randf_range(0.35, 1.0)
			pts.append(Vector3(cos(a) * r, 0.0, sin(a) * r))
		for i in 14:
			k.triangle(Vector3.ZERO, pts[i], pts[(i + 1) % 14], col, Vector3.UP)
		# отдельные капли вокруг
		for i in 6:
			var a := randf() * TAU
			var c := Vector3(cos(a), 0.0, sin(a)) * randf_range(1.0, 1.7)
			var r := randf_range(0.05, 0.16)
			for j in 6:
				var a0 := TAU * float(j) / 6.0
				var a1 := TAU * float(j + 1) / 6.0
				k.triangle(c, c + Vector3(cos(a0), 0, sin(a0)) * r, c + Vector3(cos(a1), 0, sin(a1)) * r, col, Vector3.UP)
		splat_meshes.append(k.build(MeshKit.material(0.2, 0.0)))


## Оторванная конечность: pieces — [меш, положение внутри куска], xf — где был сустав,
## length — расстояние от сустава до середины куска (вокруг неё он вращается).
func gib(pieces: Array, xf: Transform3D, vel: Vector3, length: float) -> void:
	var limit: int = GIB_LIMIT[SettingsScript.quality]
	if limit == 0:
		return
	var g: Dictionary
	if gibs.size() < limit:
		var n := Node3D.new()
		add_child(n)
		g = {"node": n, "parts": []}
		for i in 2:
			var mi := MeshInstance3D.new()
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.add_child(mi)
			g["parts"].append(mi)
		gibs.append(g)
	else:
		gib_i = (gib_i + 1) % gibs.size()
		g = gibs[gib_i]
	for i in 2:
		var mi: MeshInstance3D = g["parts"][i]
		mi.visible = i < pieces.size()
		if mi.visible:
			mi.mesh = pieces[i][0]
			var local: Transform3D = pieces[i][1]
			local.origin.y += length
			mi.transform = local
	var node: Node3D = g["node"]
	var center := xf * Vector3(0, -length, 0)
	node.global_transform = Transform3D(xf.basis, center)
	node.visible = true
	g["vel"] = vel
	g["spin"] = Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)).normalized()
	g["speed"] = randf_range(6.0, 12.0)
	g["t"] = 0.0
	g["size"] = xf.basis.get_scale().x
	g["landed"] = false


func _update_gibs(delta: float) -> void:
	for g in gibs:
		var node: Node3D = g["node"]
		if not node.visible:
			continue
		g["t"] += delta
		var t: float = g["t"]
		if t > GIB_LIFE:
			node.visible = false
			continue
		var size: float = g["size"]
		if t > GIB_LIFE - 1.0:
			node.scale = Vector3.ONE * size * (GIB_LIFE - t)
		var vel: Vector3 = g["vel"]
		var floor_y := Body.ground_height(node.global_position) + 0.07
		if vel == Vector3.ZERO:
			continue
		vel.y -= 13.0 * delta
		var p: Vector3 = node.global_position + vel * delta
		node.rotate(g["spin"], g["speed"] * delta)
		if p.y <= floor_y and vel.y < 0.0:
			p.y = floor_y
			if not g["landed"]:
				g["landed"] = true
				splat(p, randf_range(0.25, 0.45))
			vel = Vector3(vel.x * 0.45, -vel.y * 0.25, vel.z * 0.45)
			g["speed"] *= 0.4
			if vel.length() < 0.8:
				vel = Vector3.ZERO
				# ложится плашмя: ось конечности горизонтально
				var yaw := randf() * TAU
				node.global_basis = (Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5)).scaled(Vector3.ONE * size)
		node.global_position = p
		g["vel"] = vel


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
	_update_gibs(delta)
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
