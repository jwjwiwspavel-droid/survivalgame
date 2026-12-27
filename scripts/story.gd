extends Node3D
## Сюжет из пяти глав: рация, блокпост, генератор на АЗС, главврач Северин и эвакуация.
## Здесь только правила: что искать, когда приходят зомби и что говорят по рации.
## Всё, что на экране, рисует story_ui.gd.

signal message(text: String, seconds: float)
signal say(speaker: String, text: String)
signal chapter_started(number: int, title: String)
signal supply(pos: Vector3)     # сброс припасов перед тяжёлым боем
signal ended(all_pages: bool)

const Text := preload("res://scripts/story_text.gd")
const Props := preload("res://scripts/story_props.gd")
const HelicopterScript := preload("res://scripts/helicopter.gd")
const Hearing := preload("res://scripts/hearing.gd")
const Netlink := preload("res://scripts/netlink.gd")

const SAVE_PATH := "user://story.cfg"
const BLOCK := 26.0
const PICK_RANGE := 1.8
const GEN_START_TIME := 3.0
const GEN_HOLD := 40.0
const GEN_RADIUS := 22.0
const EVAC_HOLD := 60.0
const EVAC_RADIUS := 22.0

# места сюжета: совпадают с ориентирами в city_scenery.gd
const HOSPITAL_DOOR := Vector3(-78.0, 0.0, 63.5)
const SQUARE := Vector3(-78.0, 0.0, 76.0)

enum Stage { PARTS, CHECKPOINT, GENERATOR, BOSS, EVAC, DONE }

var player
var city
var spawner
var net

var stage := Stage.PARTS
var parts := 0
var pages := 0
var items: Array = []           # {"pos", "kind": "part"|"page"|"log"|"case", "n", "taken", "node"}
var generator: Node3D
var gen_on := false
var gen_t := 0.0                # заводим генератор
var defend_t := 0.0             # держимся рядом
var hold_t := 0.0               # ждём вертолёт
var spawn_t := 0.0
var boss = null
var boss_spawned := false
var boss_dead := false
var boss_wait := 0.0
var boss_call_t := 8.0
var boss_raged := false
var ambushed := false
var heli: Node3D
var heli_said := 0
var warned_t := 0.0
var active := false             # true после start()
var setup_done := false


func setup() -> void:
	if city == null or setup_done:
		return
	setup_done = true
	# части рации — в трёх домах, страницы дневника — в остальных, в парке и на площадке
	var houses: Array = city.houses
	var part_idx := 0
	for i in houses.size():
		var loot: Array = houses[i].get("loot", [])
		if loot.is_empty():
			continue
		if i % 4 == 2 and part_idx < 3:
			_add_item(loot[0], "part", part_idx)
			part_idx += 1
		elif i % 2 == 1:
			_add_item(loot[loot.size() - 1], "page", 0)
	_add_item(_landmark(Vector2i(-1, -3), Vector3(1, 0, 0), 0.0, 5.0), "page", 0)
	_add_item(_landmark(Vector2i(-3, 1), Vector3(0, 0, -1), -3.5, 3.5), "page", 0)
	# генератор на АЗС стоит всегда, заводится только по сюжету
	generator = Props.generator()
	add_child(generator)
	generator.position = _landmark(Vector2i(1, 3), Vector3(-1, 0, 0), -6.5, 4.0)


## Точка внутри особого квартала: lx — вбок, lz — в сторону фасада (как в city_scenery.gd).
func _landmark(cell: Vector2i, face: Vector3, lx: float, lz: float) -> Vector3:
	var o := Vector3(cell.x * BLOCK, 0.0, cell.y * BLOCK) + face * 3.0
	var side := Vector3(absf(face.z), 0.0, absf(face.x))
	return o + side * lx + face * lz


func _add_item(pos: Vector3, kind: String, n: int) -> Dictionary:
	var node: Node3D = Props.item(kind, n)
	node.position = pos
	add_child(node)
	var it := {"pos": pos, "kind": kind, "n": n, "taken": false, "node": node}
	items.append(it)
	return it


# ---------- сохранение по главам ----------

static func load_save() -> Dictionary:
	var cf := ConfigFile.new()
	if cf.load(SAVE_PATH) != OK:
		return {"stage": 0, "pages": 0}
	return {"stage": clampi(int(cf.get_value("story", "stage", 0)), 0, Stage.EVAC),
			"pages": clampi(int(cf.get_value("story", "pages", 0)), 0, Text.DIARY.size())}


static func write_save(at_stage: int, found_pages: int) -> void:
	var cf := ConfigFile.new()
	cf.set_value("story", "stage", at_stage)
	cf.set_value("story", "pages", found_pages)
	cf.save(SAVE_PATH)


func _save() -> void:
	# в игре по сети сюжет у каждого свой и не сохраняется
	if net == null or not net.connected:
		write_save(stage, pages)


## Где появиться, если продолжаешь с главы.
func start_point(at_stage: int) -> Vector3:
	match at_stage:
		Stage.GENERATOR:
			return Vector3(78.0, 1.0, -8.0)
		Stage.BOSS:
			return Vector3(8.0, 1.0, 78.0)
		Stage.EVAC:
			return Vector3(-78.0, 1.0, 74.0)
	return Vector3(0.0, 1.0, 0.0)


## Начало игры: from_stage — с какой главы, found — сколько страниц уже прочитано.
func start(from_stage: int = 0, found: int = 0) -> void:
	active = true
	stage = from_stage as Stage
	pages = found
	var skip := pages
	for it in items:
		if it["kind"] == "page" and skip > 0:
			_hide_item(it)
			skip -= 1
		elif it["kind"] == "part" and stage > Stage.PARTS:
			_hide_item(it)
	if stage > Stage.PARTS:
		parts = 3
	if stage > Stage.GENERATOR:
		_start_generator(false)
		defend_t = GEN_HOLD
	_enter_stage()


func _hide_item(it: Dictionary) -> void:
	it["taken"] = true
	it["node"].visible = false


func _enter_stage() -> void:
	if stage == Stage.DONE:
		return
	chapter_started.emit(stage + 1, Text.CHAPTERS[stage])
	_save()
	match stage:
		Stage.PARTS:
			_lines(Text.START)
		Stage.CHECKPOINT:
			_add_item(_landmark(Vector2i(3, -1), Vector3(0, 0, 1), 1.5, 4.5), "log", 0)
		Stage.EVAC:
			_lines(Text.EVAC)
			heli = HelicopterScript.new()
			heli.pad = SQUARE
			add_child(heli)
			supply.emit(SQUARE + Vector3(9.0, 0.0, 2.0))


func _advance(to: Stage) -> void:
	stage = to
	_enter_stage()


func _lines(list: Array) -> void:
	for l in list:
		say.emit(l[0], l[1])


# ---------- ход игры ----------

func _process(delta: float) -> void:
	if player == null or not active or stage == Stage.DONE:
		return
	var p: Vector3 = player.global_position
	warned_t -= delta
	for it in items:
		if not it["taken"] and _flat(it["pos"], p) < PICK_RANGE:
			_take(it)
	match stage:
		Stage.CHECKPOINT:
			_checkpoint(p)
		Stage.GENERATOR:
			_generator(delta, p)
		Stage.BOSS:
			_boss(delta, p)
		Stage.EVAC:
			_evac(delta, p)


func _take(it: Dictionary) -> void:
	_hide_item(it)
	Hearing.emit(get_tree(), it["pos"], 5.0)
	match it["kind"]:
		"page":
			pages = mini(pages + 1, Text.DIARY.size())
			message.emit("Дневник Кати, страница %d из %d\n«%s»" % [pages, Text.DIARY.size(), Text.DIARY[pages - 1]], 9.0)
			_save()
		"part":
			say.emit("ТЫ", "%s. %s" % [Text.PART_NAMES[parts], Text.PART_LINES[parts]])
			parts += 1
			if parts >= 3:
				_lines(Text.RADIO_ON)
				_advance(Stage.CHECKPOINT)
		"log":
			_lines(Text.LOG)
			_advance(Stage.GENERATOR)
		"case":
			_advance(Stage.EVAC)


func _checkpoint(p: Vector3) -> void:
	var at := _landmark(Vector2i(3, -1), Vector3(0, 0, 1), 0.0, 2.0)
	if ambushed or _flat(at, p) > 16.0:
		return
	ambushed = true
	_lines(Text.AMBUSH)
	for off in [Vector3(-7, 0, 6), Vector3(7, 0, 7), Vector3(-3, 0, 11), Vector3(4, 0, -4)]:
		_spawn("soldier" if off.x < 0.0 else "normal", at + off)


func _generator(delta: float, p: Vector3) -> void:
	var d := _flat(generator.position, p)
	if not gen_on:
		if d < 2.8:
			gen_t += delta
			if gen_t >= GEN_START_TIME:
				_start_generator(true)
				_lines(Text.GEN_START)
				spawn_t = 2.0
		else:
			gen_t = maxf(0.0, gen_t - delta)
		return
	Props.shake(generator)
	if d > GEN_RADIUS:
		if warned_t <= 0.0:
			warned_t = 6.0
			say.emit("ВЕРА", "Далеко ушёл! Вернись к генератору, иначе он заглохнет.")
		return
	defend_t += delta
	spawn_t -= delta
	if spawn_t <= 0.0:
		spawn_t = 6.0
		_spawn_around(generator.position, ["normal", "runner"])
		_spawn_around(generator.position, ["normal", "soldier"])
	if defend_t >= GEN_HOLD:
		_lines(Text.GEN_DONE)
		_advance(Stage.BOSS)


func _start_generator(noise: bool) -> void:
	gen_on = true
	Props.power_on(generator)
	if noise:
		Hearing.emit(get_tree(), generator.position, 60.0, true)


func _boss(delta: float, p: Vector3) -> void:
	if boss_dead:
		return
	if not boss_spawned:
		if _flat(HOSPITAL_DOOR, p) < 26.0:
			boss_spawned = true
			boss_wait = 0.0
			_lines(Text.BOSS_APPEAR)
			supply.emit(SQUARE + Vector3(-7.0, 0.0, 4.0))
			boss = _spawn("boss", HOSPITAL_DOOR)
		return
	# на клиенте в сети босс приходит от хоста чуть позже, поэтому ищем его в пуле
	if boss == null or not is_instance_valid(boss) or boss.kind != "boss" or not (boss.active or boss.dying):
		boss = _find_boss()
		if boss == null:
			boss_wait += delta
			if boss_wait > 4.0:
				boss_wait = 0.0
				boss = _spawn("boss", HOSPITAL_DOOR)
			return
	if boss.dying:
		boss_dead = true
		_lines(Text.BOSS_DOWN)
		var at: Vector3 = boss.global_position
		at.y = 0.0
		# кейс не должен оказаться внутри здания
		at.z = maxf(at.z, HOSPITAL_DOOR.z - 2.0)
		_add_item(at, "case", 0)
		return
	if not boss_raged and boss.hp_fraction() < 0.45:
		boss_raged = true
		_lines(Text.BOSS_RAGE)
		boss.enrage()
	boss_call_t -= delta
	if boss_call_t <= 0.0:
		boss_call_t = 11.0 if not boss_raged else 7.0
		get_tree().call_group("fx", "voice", boss.global_position, 0.45)
		_spawn_around(boss.global_position, ["runner", "normal"])


func _find_boss():
	if spawner == null:
		return null
	for z in spawner.pool:
		if z.kind == "boss" and z.active:
			return z
	return null


func _evac(delta: float, p: Vector3) -> void:
	if heli.landed:
		if _flat(heli.door_point(), p) < 4.5:
			stage = Stage.DONE
			write_save(0, pages)
			ended.emit(pages >= Text.DIARY.size())
		return
	if _flat(SQUARE, p) > EVAC_RADIUS:
		if warned_t <= 0.0:
			warned_t = 7.0
			say.emit("ПИЛОТ", "Не вижу тебя! Вернись на площадь.")
		return
	hold_t = minf(EVAC_HOLD, hold_t + delta)
	heli.set_progress(hold_t / EVAC_HOLD)
	if heli_said == 0 and hold_t > EVAC_HOLD * 0.5:
		heli_said = 1
		_lines(Text.HELI_NEAR)
	if heli_said == 1 and heli.landed:
		heli_said = 2
		_lines(Text.HELI_DOWN)
	spawn_t -= delta
	if spawn_t <= 0.0:
		spawn_t = 7.0
		_spawn_around(SQUARE, ["normal", "runner", "bloater"])
		_spawn_around(SQUARE, ["normal", "runner"])


func _spawn_around(center: Vector3, kinds: Array) -> void:
	if spawner == null:
		return
	var at: Vector3 = center + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(9.0, 15.0)
	at.y = 0.05
	_spawn(kinds[randi() % kinds.size()], at)


## Сюжетный зомби. В сети его создаёт хост: клиент только просит.
func _spawn(kind: String, at: Vector3):
	if spawner == null:
		return null
	at.y = 0.05
	if Netlink.is_client():
		net.send_story_spawn(kind, at)
		return null
	return spawner.spawn_story(kind, at)


# ---------- что показывать игроку ----------

## Текст цели для HUD.
func objective() -> String:
	match stage:
		Stage.PARTS:
			return "Найди части рации в домах: %d из 3" % parts
		Stage.CHECKPOINT:
			return "Забери журнал с кодами на военном блокпосту"
		Stage.GENERATOR:
			if not gen_on:
				if gen_t > 0.0:
					return "Заводим генератор... %d%%" % int(gen_t / GEN_START_TIME * 100.0)
				return "Запусти генератор на АЗС «Восток»"
			return "Защищай генератор: %d из %d с" % [int(defend_t), int(GEN_HOLD)]
		Stage.BOSS:
			if boss_dead:
				return "Забери синий кейс с антидотом"
			return "Иди к больнице" if not boss_spawned else "Победи главврача Северина"
		Stage.EVAC:
			if heli != null and heli.landed:
				return "К вертолёту!"
			return "Держись на площади: %d из %d с" % [int(hold_t), int(EVAC_HOLD)]
	return "Ты выбрался из Заречного"


## Куда идти сейчас: точка для стрелки и светового столба, или null.
func target():
	if not active:
		return null
	var p: Vector3 = player.global_position
	match stage:
		Stage.PARTS:
			var best = null
			var best_d := INF
			for it in items:
				if it["kind"] == "part" and not it["taken"] and _flat(it["pos"], p) < best_d:
					best_d = _flat(it["pos"], p)
					best = it["pos"]
			return best
		Stage.CHECKPOINT:
			return _item_pos("log")
		Stage.GENERATOR:
			return generator.position
		Stage.BOSS:
			if boss_dead:
				return _item_pos("case")
			if boss_spawned and boss != null and is_instance_valid(boss):
				return boss.global_position
			return HOSPITAL_DOOR
		Stage.EVAC:
			return heli.door_point() if heli != null and heli.landed else SQUARE
	return null


func _item_pos(kind: String):
	for it in items:
		if it["kind"] == kind and not it["taken"]:
			return it["pos"]
	return null


## Доля здоровья босса для полоски, или -1, когда полоска не нужна.
func boss_health() -> float:
	if stage != Stage.BOSS or boss_dead or boss == null or not is_instance_valid(boss) or not boss.active:
		return -1.0
	return boss.hp_fraction()


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
