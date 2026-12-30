extends Node3D
## Погода: дождь и редкие молнии. Вспышка на миг освещает толпу зомби у дома, потом докатывается гром.
## На слабом качестве (НИЗКОЕ) погоды нет, чтобы не грузить телефон.

const SettingsScript := preload("res://scripts/settings.gd")
const RATE := 22050
const FLASH_TIME := 0.4

var follow: Node3D            # камера: погода всегда вокруг игрока
var day_night
var city
var spawner
var storm := 0.0              # 0..1: плавно нарастает, пока идёт дождь

var enabled := true
var raining := false
var _phase_t := 35.0          # секунд до смены: сухо / дождь
var _strike_t := 0.0          # секунд до следующей молнии
var _flash_t := 0.0           # > 0, пока идёт вспышка
var _thunder_t := -1.0        # > 0: гром ещё не прозвучал
var _strike_pos := Vector3.ZERO
var _quality_seen := -1
var _rain: CPUParticles3D
var _light: OmniLight3D
var _flash_rect: ColorRect
var _rain_sound: AudioStreamPlayer
var _thunder_sound: AudioStreamPlayer


func _ready() -> void:
	_rain = CPUParticles3D.new()
	_rain.amount = 240
	_rain.lifetime = 0.8
	_rain.preprocess = 0.8
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(16.0, 0.5, 16.0)
	_rain.position = Vector3(0.0, 9.0, 0.0)
	_rain.direction = Vector3.DOWN
	_rain.spread = 3.0
	_rain.initial_velocity_min = 13.0
	_rain.initial_velocity_max = 15.0
	_rain.gravity = Vector3.ZERO
	_rain.particle_flag_align_y = true   # капля вытягивается вдоль падения
	var streak := BoxMesh.new()
	streak.size = Vector3(0.012, 0.4, 0.012)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.75, 0.82, 0.95, 0.35)
	streak.material = mat
	_rain.mesh = streak
	_rain.emitting = false
	_rain.visible = false
	add_child(_rain)

	_light = OmniLight3D.new()
	_light.omni_range = 38.0
	_light.light_color = Color(0.8, 0.88, 1.0)
	_light.light_energy = 0.0
	_light.shadow_enabled = false
	_light.visible = false
	add_child(_light)

	var layer := CanvasLayer.new()
	layer.layer = 8
	add_child(layer)
	_flash_rect = ColorRect.new()
	_flash_rect.color = Color(0.85, 0.9, 1.0, 0.0)
	_flash_rect.visible = false
	_flash_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_flash_rect)

	_rain_sound = AudioStreamPlayer.new()
	_rain_sound.stream = _make_rain_loop()
	_rain_sound.volume_db = -30.0
	add_child(_rain_sound)
	_thunder_sound = AudioStreamPlayer.new()
	_thunder_sound.stream = _make_thunder()
	_thunder_sound.volume_db = -3.0
	add_child(_thunder_sound)


func _process(delta: float) -> void:
	_check_quality()
	if not enabled:
		return
	if follow != null:
		global_position = follow.global_position
	_update_phase(delta)
	storm = move_toward(storm, 1.0 if raining else 0.0, delta * 0.25)
	if day_night != null:
		day_night.storm = storm

	_rain.emitting = raining
	_rain.visible = storm > 0.01
	if raining and not _rain_sound.playing:
		_rain_sound.play()
	elif not raining and storm < 0.01 and _rain_sound.playing:
		_rain_sound.stop()
	if _rain_sound.playing:
		_rain_sound.volume_db = linear_to_db(maxf(storm * 0.7, 0.001))

	if raining:
		_strike_t -= delta
		if _strike_t <= 0.0:
			_strike()
	if _thunder_t > 0.0:
		_thunder_t -= delta
		if _thunder_t <= 0.0:
			_thunder_t = -1.0
			_thunder_sound.pitch_scale = randf_range(0.85, 1.1)
			_thunder_sound.play()
	if _flash_t > 0.0:
		_flash_t = maxf(_flash_t - delta, 0.0)
		_update_flash()
	elif _light.visible or _flash_rect.visible:
		_set_flash(0.0, 0.0)


## Сухо и дождь сменяют друг друга; ночью дождь обычно дольше.
func _update_phase(delta: float) -> void:
	_phase_t -= delta
	if _phase_t > 0.0:
		return
	raining = not raining
	if raining:
		_phase_t = randf_range(50.0, 110.0)
		_strike_t = randf_range(4.0, 8.0)
	else:
		_phase_t = randf_range(90.0, 180.0)


func _strike() -> void:
	var night: bool = day_night != null and day_night.is_night()
	_strike_pos = _pick_strike_point()
	_flash_t = FLASH_TIME
	_thunder_t = randf_range(0.8, 2.6)     # гром приходит с задержкой: чем дальше, тем позже
	_strike_t = randf_range(8.0, 16.0) if night else randf_range(22.0, 40.0)
	if not night:
		_set_flash(_flash_rect.color.a, 0.0)


## Вспышка ночью освещает толпу: зомби рядом с игроком, а если их нет — дом у дороги.
func _pick_strike_point() -> Vector3:
	var p: Vector3 = follow.global_position if follow != null else Vector3.ZERO
	var crowd: Array = []
	if spawner != null:
		for z in spawner.pool:
			if z.active and z.global_position.distance_to(p) < 45.0:
				crowd.append(z)
	if not crowd.is_empty():
		var z = crowd[randi() % crowd.size()]
		return z.global_position + Vector3(0.0, 3.5, 0.0)
	if city != null:
		var best = null
		var best_d := 60.0
		for h in city.houses:
			var d: float = (h["center"] as Vector3).distance_to(p)
			if d < best_d:
				best_d = d
				best = h
		if best != null:
			var face: Vector3 = best["face"]
			return (best["center"] as Vector3) + face * 4.0 + Vector3(0.0, 3.0, 0.0)
	return p + Vector3(0.0, 12.0, -10.0)


func _update_flash() -> void:
	var night: bool = day_night != null and day_night.is_night()
	var k := clampf(_flash_t / FLASH_TIME, 0.0, 1.0)
	# короткие вспышки подряд, как настоящая молния
	var flick := 1.0 if fmod(_flash_t * 12.0, 1.0) > 0.45 else 0.25
	_set_flash((0.35 if night else 0.22) * k * flick, 9.0 * k * flick if night else 0.0)
	if night:
		_light.global_position = _strike_pos


## Белая вспышка на экране и свет молнии. Выключенные прячутся, чтобы не стоили ничего.
func _set_flash(alpha: float, energy: float) -> void:
	_flash_rect.color.a = alpha
	_flash_rect.visible = alpha > 0.0
	_light.light_energy = energy
	_light.visible = energy > 0.0


func _check_quality() -> void:
	var q: int = SettingsScript.quality
	if q == _quality_seen:
		return
	_quality_seen = q
	enabled = q > 0
	if enabled:
		_rain.amount = 420 if q == 2 else 240
		return
	raining = false
	storm = 0.0
	_flash_t = 0.0
	_thunder_t = -1.0
	_rain.emitting = false
	_rain.visible = false
	_set_flash(0.0, 0.0)
	_rain_sound.stop()
	if day_night != null:
		day_night.storm = 0.0


## Шум дождя: белый шум, сглаженный фильтром. Зацикливается.
func _make_rain_loop() -> AudioStreamWAV:
	var count := RATE * 2
	var data := PackedByteArray()
	data.resize(count * 2)
	var low := 0.0
	for i in count:
		low = lerpf(low, randf_range(-1.0, 1.0), 0.35)
		var s := randf_range(-1.0, 1.0) * 0.3 + low * 0.25
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = count
	wav.data = data
	return wav


## Гром: низкий раскат с затуханием.
func _make_thunder() -> AudioStreamWAV:
	var count := int(RATE * 3.0)
	var data := PackedByteArray()
	data.resize(count * 2)
	var low := 0.0
	for i in count:
		var t := float(i) / RATE
		var env := minf(1.0, t * 5.0) * exp(-t * 1.1)
		low = lerpf(low, randf_range(-1.0, 1.0), 0.02)
		var s := low * 6.0 * env
		data.encode_s16(i * 2, int(clampf(s, -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav
