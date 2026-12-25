extends Node3D
## Сюжет: три части рации в домах, пять записок, сигнал эвакуации и 60 секунд у больницы.
## Цели показываются в углу экрана; части и записки — светящиеся метки в домах.

signal message(text: String, seconds: float)
signal ended

const BLOCK := 26.0            # размер квартала, как в city_builder.gd
const HOSPITAL_RADIUS := 22.0
const HOLD_TIME := 60.0
const PICK_RANGE := 1.8
const PART_NAMES := ["батарею", "антенну", "плату"]
const NOTES := [
	"Мама ушла к больнице за лекарствами. Не открывайте дверь после заката.",
	"Они не спят. Они слушают. Не кричите, даже если очень страшно.",
	"Окна держат, только если их укрепить дважды. Одни доски не спасают.",
	"Из парка видно площадку на крыше больницы. Туда сядет вертолёт.",
	"Рация работает, только если собрать все три части: батарею, антенну и плату.",
]
const INTRO := "Город закрыт. Радио хрипит: соберите рацию и поймайте сигнал эвакуации."

var player
var city
var phase := 0                 # 0 — части рации, 1 — к больнице, 2 — ждём вертолёт, 3 — конец
var parts := 0
var notes_found := 0
var hold_t := 0.0
var hospital_pos := Vector3.ZERO
var items: Array = []          # {"pos", "kind": "part"|"note", "n", "taken", "node"}
var setup_done := false


func setup() -> void:
	if city == null or setup_done:
		return
	setup_done = true
	# части и записки — в домах, по фиксированному порядку, чтобы мир был одинаковым
	var houses: Array = city.houses
	var part_idx := 0
	var note_idx := 0
	for i in houses.size():
		var h: Dictionary = houses[i]
		var loot: Array = h.get("loot", [])
		if loot.is_empty():
			continue
		if i % 4 == 2 and part_idx < 3:
			_add_item(loot[0], "part", part_idx)
			part_idx += 1
		elif i % 2 == 1 and note_idx < NOTES.size():
			_add_item(loot[loot.size() - 1], "note", note_idx)
			note_idx += 1
	# больница: первый квартал этого типа
	for key in city.block_kinds:
		if city.block_kinds[key] == "hospital":
			hospital_pos = Vector3(key.x * BLOCK, 0.0, key.y * BLOCK)
			break


func _add_item(pos: Vector3, kind: String, n: int) -> void:
	var node := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.22
	sph.height = 0.44
	node.mesh = sph
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.4, 0.9, 1.0) if kind == "part" else Color(0.95, 0.95, 0.85)
	mat.emission_enabled = true
	mat.emission = mat.albedo_color
	mat.emission_energy_multiplier = 1.6
	node.material_override = mat
	node.position = pos + Vector3(0.0, 0.5, 0.0)
	add_child(node)
	items.append({"pos": pos, "kind": kind, "n": n, "taken": false, "node": node})


## Вызывается при старте игры: вступительное сообщение.
func start() -> void:
	message.emit(INTRO, 8.0)


func _process(delta: float) -> void:
	if player == null or phase >= 3:
		return
	var p: Vector3 = player.global_position
	for it in items:
		if it["taken"]:
			continue
		if _flat_dist(it["pos"], p) < PICK_RANGE:
			it["taken"] = true
			it["node"].visible = false
			if it["kind"] == "part":
				_take_part()
			else:
				_take_note(it["n"])
	if phase == 1 and _flat_dist(hospital_pos, p) < HOSPITAL_RADIUS:
		phase = 2
		message.emit("Вертолёт на связи. Держитесь у больницы 60 секунд!", 6.0)
	elif phase == 2 and _flat_dist(hospital_pos, p) < HOSPITAL_RADIUS:
		hold_t += delta
		if hold_t >= HOLD_TIME:
			phase = 3
			ended.emit()


func _take_part() -> void:
	parts += 1
	if parts < 3:
		message.emit("Нашли %s для рации. Осталось частей: %d" % [PART_NAMES[parts - 1], 3 - parts], 4.0)
		return
	phase = 1
	message.emit("Рация собрана! Сигнал пойман: эвакуация в больнице. Добирайтесь!", 8.0)


func _take_note(n: int) -> void:
	notes_found += 1
	message.emit("Записка: «%s»" % NOTES[n], 8.0)


## Текст цели для HUD.
func objective() -> String:
	match phase:
		0:
			return "ЦЕЛЬ: найти части рации (%d из 3)" % parts
		1:
			return "ЦЕЛЬ: добраться до больницы, %d м" % int(_flat_dist(hospital_pos, player.global_position))
		2:
			return "ЦЕЛЬ: держаться у больницы, %d из %d с" % [int(hold_t), int(HOLD_TIME)]
	return "ЭВАКУАЦИЯ ПРОЙДЕНА"


func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
