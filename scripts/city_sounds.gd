extends Node3D
## Звуки города: далёкая сирена, стук в дверь, шаги за стеной.
## Играют изредка и сами по себе, чтобы игрок не был один в тишине.
## Звуки 3D: сирена — далеко, стук — у конкретного дома, шаги — за препятствием.

const RATE := 22050

var player
var city
var day_night

var _timer := 6.0
var _queue: Array = []        # [секунд до звука, поток, позиция, громкость]
var _voices: Array = []
var _voice_i := 0
var _siren: AudioStreamWAV
var _bang: AudioStreamWAV
var _step: AudioStreamWAV


func _ready() -> void:
	for i in 4:
		var v := AudioStreamPlayer3D.new()
		v.max_distance = 160.0
		add_child(v)
		_voices.append(v)
	_siren = _make_siren()
	_bang = _make_bang()
	_step = _make_step()


func _process(delta: float) -> void:
	if player == null or day_night == null:
		return
	for i in range(_queue.size() - 1, -1, -1):
		_queue[i][0] -= delta
		if _queue[i][0] <= 0.0:
			_play(_queue[i][1], _queue[i][2], _queue[i][3])
			_queue.remove_at(i)
	_timer -= delta
	if _timer <= 0.0:
		_timer = randf_range(9.0, 18.0)
		_pick_event()


func _pick_event() -> void:
	var night: bool = day_night.is_night()
	var r := randf()
	var siren_chance := 0.35 if night else 0.2
	if r < siren_chance:
		_siren_event()
	elif r < siren_chance + 0.3:
		_door_event()
	else:
		_footsteps_event()


## Сирена где-то вдали, с неизвестной стороны.
func _siren_event() -> void:
	var dir := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
	var pos: Vector3 = player.global_position + dir * 140.0
	pos.y = 3.0
	_play(_siren, pos, -6.0)


## Стук в дверь: три удара подряд у дома, который рядом, но не вплотную.
func _door_event() -> void:
	if city == null:
		return
	var near := []
	for h in city.houses:
		var door: Vector3 = h["door"]
		var d := door.distance_to(player.global_position)
		if d > 30.0 and d < 90.0:
			near.append(door)
	if near.is_empty():
		return
	var door: Vector3 = near[randi() % near.size()] + Vector3(0.0, 1.2, 0.0)
	for i in 3:
		_queue.append([i * randf_range(0.5, 0.65), _bang, door, -4.0 - i * 2.0])


## Шаги за стеной: ищем точку рядом с игроком, которую не видно (между ней и игроком стена).
## Шаги идут медленно и каждый раз чуть ближе: кто-то крадётся.
func _footsteps_event() -> void:
	var space := get_world_3d().direct_space_state
	var p: Vector3 = player.global_position
	for i in 24:
		var dir := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
		var pos := p + dir * randf_range(5.0, 14.0)
		pos.y = 1.0
		var ray := PhysicsRayQueryParameters3D.create(p + Vector3(0.0, 1.0, 0.0), pos, 1)
		if space.intersect_ray(ray).is_empty():
			continue
		var steps := randi_range(4, 6)
		for s in steps:
			var at: Vector3 = pos.move_toward(p, 0.6 * s)
			_queue.append([s * randf_range(0.4, 0.5), _step, at, -10.0])
		return


func _play(wav: AudioStreamWAV, pos: Vector3, db: float) -> void:
	var v: AudioStreamPlayer3D = _voices[_voice_i]
	_voice_i = (_voice_i + 1) % _voices.size()
	v.stream = wav
	v.pitch_scale = randf_range(0.9, 1.1)
	v.volume_db = db
	v.global_position = pos
	v.play()


func _wav(data: PackedByteArray) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav


## Сирена: тон плавно ходит вверх-вниз, в начале и в конце плавное нарастание и затухание.
func _make_siren() -> AudioStreamWAV:
	var count := int(RATE * 4.0)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	for i in count:
		var t := float(i) / RATE
		var f := 760.0 + 220.0 * sin(TAU * t / 2.0)
		phase += TAU * f / RATE
		var env := minf(1.0, t * 1.5) * minf(1.0, (4.0 - t) * 1.5)
		var s := (sin(phase) * 0.8 + sin(phase * 2.0) * 0.15) * env * 0.5
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32000.0))
	return _wav(data)


## Удар в дверь: низкий толчок и резкий треск в начале.
func _make_bang() -> AudioStreamWAV:
	var count := int(RATE * 0.7)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t := float(i) / RATE
		var thump := sin(TAU * 70.0 * t) * exp(-t * 7.0)
		var crack := randf_range(-1.0, 1.0) * exp(-t * 30.0)
		var s := thump * 0.9 + crack * 0.7
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32000.0))
	return _wav(data)


## Один шаг: короткий глухой удар с шуршанием.
func _make_step() -> AudioStreamWAV:
	var count := int(RATE * 0.16)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t := float(i) / RATE
		var s := (randf_range(-1.0, 1.0) * 0.35 + sin(TAU * 95.0 * t) * 0.8) * exp(-t * 55.0)
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32000.0))
	return _wav(data)
