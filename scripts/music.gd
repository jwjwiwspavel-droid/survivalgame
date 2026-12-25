extends Node
## Музыка без внешних файлов: два зацикленных трека, которые генерируются кодом при запуске.
## Спокойный трек — низкий дрон, слышен днём и ночью. Тревожный — пульс сердца и напряжённый гул,
## он нарастает, когда за игроком гонятся зомби. Переход между ними плавный.

const ZombieScript := preload("res://scripts/zombie.gd")
const RATE := 11025          # низкие частоты звучат и на 11 кГц, зато генерация быстрее
const LOOP := 8.0            # секунд; все частоты подобраны так, чтобы уложить целое число периодов
const HEART_HZ := 1.25       # 10 ударов за цикл
const FADE_SPEED := 0.8      # скорость появления и затихания музыки
const TENSION_SPEED := 0.6   # скорость нарастания напряжения

var spawner
var day_night
var enabled := false         # главный переключатель: игра идёт и игрок не в меню

var calm: AudioStreamPlayer
var tense: AudioStreamPlayer
var fade := 0.0              # общая громкость 0..1
var tension := 0.0           # 0 — тихо, 1 — за игроком гонятся
var _target_tension := 0.0
var _check_t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	calm = AudioStreamPlayer.new()
	calm.stream = _make_calm()
	calm.volume_db = -80.0
	add_child(calm)
	tense = AudioStreamPlayer.new()
	tense.stream = _make_tense()
	tense.volume_db = -80.0
	add_child(tense)
	calm.play()
	tense.play()


func _process(delta: float) -> void:
	_check_t -= delta
	if _check_t <= 0.0:
		_check_t = 0.25
		_target_tension = _compute_tension()
	tension = move_toward(tension, _target_tension, delta * TENSION_SPEED)

	var on := enabled and not get_tree().paused
	fade = move_toward(fade, 1.0 if on else 0.0, delta * FADE_SPEED)
	var night: bool = day_night != null and day_night.is_night()
	var calm_level := (0.5 if night else 0.3) * (1.0 - tension) * fade
	var tense_level := 0.6 * tension * fade
	calm.volume_db = linear_to_db(maxf(calm_level, 0.0001))
	tense.volume_db = linear_to_db(maxf(tense_level, 0.0001))


## Сколько зомби сейчас гонятся за игроком или бьют его: три и больше дают полное напряжение.
func _compute_tension() -> float:
	if spawner == null:
		return 0.0
	var n := 0
	for z in spawner.pool:
		if z.active and not z.dying and (z.state == ZombieScript.State.CHASE or z.state == ZombieScript.State.ATTACK):
			n += 1
	return clampf(float(n) / 3.0, 0.0, 1.0)


func _make_calm() -> AudioStreamWAV:
	var count := int(RATE * LOOP)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t := float(i) / RATE
		var s := 0.0
		s += 0.5 * sin(TAU * 55.0 * t)                                  # A1 — основа
		s += 0.3 * sin(TAU * 82.5 * t)                                  # E2 — квинта
		s += 0.12 * sin(TAU * 220.0 * t) * (0.6 + 0.4 * sin(TAU * 0.125 * t))  # мягкий пад, медленно дышит
		s += 0.06 * sin(TAU * 330.0 * t + 0.5 * sin(TAU * 0.25 * t))    # тихий верх, плывёт по фазе
		data.encode_s16(i * 2, int(clampf(s * 0.8, -1.0, 1.0) * 32000.0))
	return _wav(data, count)


func _make_tense() -> AudioStreamWAV:
	var count := int(RATE * LOOP)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t := float(i) / RATE
		var s := 0.0
		s += 0.4 * sin(TAU * 55.0 * t) + 0.35 * sin(TAU * 78.0 * t)     # гул, почти тритон: тревожно
		# сердцебиение: «тук» и чуть позже «тук-тук» за каждый удар
		var beat := fmod(t * HEART_HZ, 1.0)
		var env := exp(-beat * 9.0)
		var dub := 0.0
		if beat > 0.3:
			dub = exp(-(beat - 0.3) * 12.0)
		s += 0.7 * sin(TAU * 48.0 * t) * (env + 0.6 * dub)
		data.encode_s16(i * 2, int(clampf(s * 0.7, -1.0, 1.0) * 32000.0))
	return _wav(data, count)


func _wav(data: PackedByteArray, count: int) -> AudioStreamWAV:
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = count
	return wav
