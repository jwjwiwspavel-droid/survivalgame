extends Node3D
## Пул зомби: заранее создаём несколько объектов и переиспользуем их (object pooling).
## Нет постоянных new/free, поэтому меньше нагрузки на телефон.
## Зомби вылезают из-под земли на свободном месте недалеко от игрока и пропадают, когда уходят далеко.

const ZombieScript := preload("res://scripts/zombie.gd")
const INTERMISSION := 10.0
const SettingsScript := preload("res://scripts/settings.gd")

signal wave_started(number: int)
signal wave_cleared(number: int)
signal zombie_killed(kind: String, shooter: int)

@export var pool_size := 16
const LOW_CAP := 10   # на низком качестве одновременно живых зомби не больше
@export var spawn_min := 9.0
@export var spawn_max := 30.0
@export var despawn_dist := 90.0

var pool: Array = []
var targets: Array = []       # на кого охотятся зомби: игрок на хосте и второй игрок (по сети)
var puppet := false           # клиент: зомби ведёт хост, спавнер только принимает снимки
var retarget_t := 0.0
var city   # для района: больница, парк, гараж
var player
var day_night
var timer := 2.0
var kills := 0
var wave := 0
var to_spawn := 0
var intermission := 6.0
var hunt_t := 0.0


func setup(p, dn) -> void:
	player = p
	day_night = dn
	for z in pool:
		z.player = player


func _ready() -> void:
	ZombieScript.prewarm()
	for i in pool_size:
		var z = ZombieScript.new()
		z.slot = pool.size()
		add_child(z)
		z.died.connect(_on_died)
		pool.append(z)


## Клиент в сети: спавнер не решает ничего, только показывает снимки хоста.
func set_puppet(on: bool) -> void:
	puppet = on
	set_process(not on)
	for z in pool:
		z.puppet = on


## Снимок всех зомби пула для второго игрока.
func pack_snapshot() -> Array:
	var out := []
	for z in pool:
		out.append(z.net_pack())
	return out


## Клиент: применяет снимок пула от хоста.
func apply_snapshot(list: Array) -> void:
	for e in list:
		var i: int = e[0]
		if i >= 0 and i < pool.size():
			pool[i].net_apply(e)


## Клиент: счётчики волны от хоста.
func apply_state(d: Dictionary) -> void:
	wave = d["wave"]
	kills = d["kills"]
	intermission = d["inter"]
	to_spawn = d["left"]


## Удар второго игрока: считает хост, с id стрелявшего для наград.
func hit_from_net(slot: int, amount: float, at: Vector3, head_mult: float, shooter: int, source: Vector3) -> void:
	if slot < 0 or slot >= pool.size():
		return
	var z = pool[slot]
	if z.active:
		z.take_hit(amount, at, head_mult, shooter, source)


## Центр внимания волны: между игроками, если их двое.
func focus_pos() -> Vector3:
	if targets.size() < 2:
		return player.global_position
	var sum := Vector3.ZERO
	var n := 0
	for t in targets:
		if is_instance_valid(t):
			sum += t.global_position
			n += 1
	return sum / float(maxi(n, 1))


## Каждый зомби гонится за ближайшим из игроков.
func _retarget(delta: float) -> void:
	if targets.size() < 2:
		return
	retarget_t -= delta
	if retarget_t > 0.0:
		return
	retarget_t = 0.5
	for z in pool:
		if not z.active or z.dying:
			continue
		var best = null
		var best_d := 1e9
		for t in targets:
			if not is_instance_valid(t):
				continue
			var d := _flat_dist(z.global_position, t.global_position)
			if d < best_d:
				best_d = d
				best = t
		if best != null:
			z.player = best


func _process(delta: float) -> void:
	if player == null or day_night == null:
		return
	var night: bool = day_night.is_night()
	var p: Vector3 = focus_pos()
	_retarget(delta)

	# перерыв между волнами
	if intermission > 0.0:
		intermission -= delta
		if intermission <= 0.0:
			_start_wave()
		return

	hunt_t -= delta
	var hunting := hunt_t <= 0.0
	if hunting:
		hunt_t = 1.5

	var active := 0
	for z in pool:
		if not z.active:
			continue
		if z.state == ZombieScript.State.EMERGE:
			active += 1
			continue
		var d := _flat_dist(z.global_position, p)
		# считаем, сколько зомби не может добраться до игрока (застрял за домом и т.п.)
		var lost: float = z.get_meta("lost", 0.0)
		lost = 0.0 if z.sees else lost + delta
		z.set_meta("lost", lost)
		# главврач не исчезает; брошенные позади зомби из засад исчезают, но не возвращаются
		if z.kind != "boss" and (d > despawn_dist or lost > (25.0 if d >= 18.0 else 45.0)):
			z.deactivate()
			if not z.story:
				to_spawn += 1   # появится снова ближе к игроку
			continue
		active += 1
		# волна идёт на игрока, даже если его не видно
		if hunting and not z.sees and (z.state == ZombieScript.State.IDLE or z.state == ZombieScript.State.PATROL):
			z.state = ZombieScript.State.PATROL
			z.patrol_target = p
			z.alerted = d > 20.0

	if to_spawn <= 0:
		if active == 0:
			intermission = INTERMISSION
			wave_cleared.emit(wave)
		return

	var cap := mini(4 + wave, pool_size if night else pool_size - 3)
	if SettingsScript.quality == 0:
		cap = mini(cap, LOW_CAP)
	timer -= delta
	if timer <= 0.0 and active < cap:
		timer = maxf(0.6, 2.0 - 0.12 * wave)
		for z in pool:
			if not z.active and not z.dying:
				z.set_meta("lost", 0.0)
				var sp: Vector3 = _find_spawn_point(p)
				var district: String = city.district_at(sp) if city != null else "city"
				z.activate(sp, _pick_kind(night, district), true, night)
				to_spawn -= 1
				break


## Зомби по сюжету (засада, оборона, главврач): берётся свободный из пула, а если пул занят —
## самый дальний обычный.
func spawn_story(kind: String, at: Vector3):
	# главврач один, даже если его вызвали оба игрока
	if kind == "boss":
		for z in pool:
			if z.kind == "boss" and z.active:
				return z
	var free = null
	var alive := 0
	for z in pool:
		if z.active:
			alive += 1
		elif free == null and not z.dying:
			free = z
	if SettingsScript.quality == 0 and kind != "boss" and alive >= LOW_CAP:
		free = null   # заменим самого дальнего вместо того, чтобы добавить ещё одного
	if free == null:
		var far := -1.0
		for z in pool:
			if z.active and not z.story and _flat_dist(z.global_position, at) > far:
				far = _flat_dist(z.global_position, at)
				free = z
		if free == null:
			return null
		free.deactivate()
		to_spawn += 1
	# не внутри стены или машины
	if kind != "boss":
		var shape := BoxShape3D.new()
		shape.size = Vector3(1.0, 1.4, 1.0)
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = shape
		q.collision_mask = 1
		var space := get_world_3d().direct_space_state
		for i in 8:
			q.transform = Transform3D(Basis.IDENTITY, at + Vector3(0, 0.95, 0))
			if space.intersect_shape(q, 1).is_empty():
				break
			at += Vector3.FORWARD.rotated(Vector3.UP, i * 2.4) * (1.5 + i * 0.6)
	free.set_meta("lost", 0.0)
	free.activate(at, kind, true, false)
	free.story = true
	free.state = ZombieScript.State.EMERGE
	return free


func _start_wave() -> void:
	wave += 1
	# размер волны растёт с номером и зависит от сложности
	to_spawn = maxi(3, roundi((5 + wave * 3) * SettingsScript.DIFFICULTY_COUNT[SettingsScript.difficulty]))
	timer = 0.5
	wave_started.emit(wave)


## Сколько зомби осталось убить в текущей волне.
func remaining() -> int:
	var n := to_spawn
	for z in pool:
		if z.active:
			n += 1
	return n


## Место, где зомби вылезет из земли: недалеко от игрока, чаще впереди него.
func _find_spawn_point(p: Vector3) -> Vector3:
	var forward: Vector3 = -player.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var space := get_world_3d().direct_space_state
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.3, 1.4, 1.3)
	# в утреннем тумане игрок видит хуже, поэтому зомби выходят ближе
	var far: float = spawn_max
	if day_night != null:
		far = lerpf(spawn_max, spawn_min + 8.0, day_night.morning * 0.8)
	for i in 30:
		var dir := forward.rotated(Vector3.UP, randf_range(-1.0, 1.0))
		if randf() > 0.6:
			dir = Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
		var pos := p + dir * randf_range(spawn_min, far)
		pos.y = 0.05
		if absf(pos.x) > 150.0 or absf(pos.z) > 150.0:
			continue
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = shape
		q.transform = Transform3D(Basis.IDENTITY, pos + Vector3(0, 0.95, 0))
		q.collision_mask = 3
		if not space.intersect_shape(q, 1).is_empty():
			continue
		# не за стеной, иначе зомби застрянет во дворе или внутри дома
		var ray := PhysicsRayQueryParameters3D.create(p + Vector3(0, 0.6, 0), pos + Vector3(0, 0.6, 0), 1)
		if i < 20 and not space.intersect_ray(ray).is_empty():
			continue
		return pos
	return _find_street_point(p)


func _find_street_point(p: Vector3) -> Vector3:
	# Город построен вокруг двух главных улиц (X=0 и Z=0).
	# Ищем свободную точку на одной из них, а не случайную точку внутри квартала.
	for _i in 24:
		var along := randf_range(-150.0, 150.0)
		var pos: Vector3
		if randf() < 0.5:
			pos = Vector3(randf_range(-2.8, 2.8), 0.15, along)
		else:
			pos = Vector3(along, 0.15, randf_range(-2.8, 2.8))
		var d := _flat_dist(pos, p)
		if d > spawn_min and d < spawn_max:
			return pos

	# Безопасная резервная точка остаётся на центральной улице.
	if absf(p.x) > absf(p.z):
		return Vector3(0.0, 0.15, clampf(p.z + spawn_min, -150.0, 150.0))
	return Vector3(clampf(p.x + spawn_min, -150.0, 150.0), 0.15, 0.0)


func _pick_kind(night: bool, district: String = "city") -> String:
	# новые виды открываются с ростом волны; ночью они встречаются чаще
	var mult := 1.5 if night else 1.0
	var r := randf()
	var chances := {
		"mutant": minf(0.03 * (wave - 3), 0.12),
		"soldier": minf(0.05 * (wave - 2), 0.14),
		"bloater": minf(0.06 * (wave - 2), 0.14),
		"runner": minf(0.12 * (wave - 1), 0.3),
	}
	# район меняет состав: в больнице больше раздутых и мутантов, в парке — бегунов, в гараже — военных
	match district:
		"hospital":
			if wave >= 2:
				chances["bloater"] = maxf(chances["bloater"], 0.0) + 0.14
			if wave >= 3:
				chances["mutant"] = maxf(chances["mutant"], 0.0) + 0.05
		"park":
			chances["runner"] = maxf(chances["runner"], 0.0) + 0.15
		"garage":
			if wave >= 2:
				chances["soldier"] = maxf(chances["soldier"], 0.0) + 0.14
	for kind in chances:
		var c: float = maxf(chances[kind], 0.0) * mult
		if r < c:
			return kind
		r -= c
	return "normal"


func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _on_died(z) -> void:
	kills += 1
	zombie_killed.emit(z.kind, z.last_shooter)
