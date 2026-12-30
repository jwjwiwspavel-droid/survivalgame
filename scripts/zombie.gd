extends CharacterBody3D
## Зомби пяти типов. Тело — скелет из шарниров (таз, колени, позвоночник, челюсть, локти),
## на каждом шарнире свой подробный меш. Все анимации рассчитываются кодом.
## Состояния: EMERGE (вылезает из-под земли), IDLE, PATROL, CHASE, ATTACK.

signal died(zombie)

enum State { IDLE, PATROL, CHASE, ATTACK, EMERGE }

const ZombieModel := preload("res://scripts/zombie_model.gd")
const MeshKit := preload("res://scripts/meshkit.gd")
const GraveScript := preload("res://scripts/grave.gd")
const SettingsScript := preload("res://scripts/settings.gd")
const Netlink := preload("res://scripts/netlink.gd")
const Body := preload("res://scripts/zombie_body.gd")
const DOWN_TIME := 2.25         # сколько длится «сбили с ног»: падение, лежит, встаёт
# ночные зомби крупнее, живучее, сильнее бьют и бегают чуть быстрее
const NIGHT_SIZE := 1.14
const NIGHT_HP := 1.3
const NIGHT_DMG := 1.3
const NIGHT_SPEED := 1.12

const GRAVITY := 18.0
const HEAR_RANGE := 30.0
const EMERGE_TIME := 2.8

# walk/run — скорость, hp — здоровье, dmg — урон, detect — дальность обнаружения,
# reach — дальность удара, radius/height — капсула, armor — множитель получаемого урона,
# hit — длительность удара, cd — пауза между ударами, stride — длина шага
const TYPES := {
	"normal": {"walk": 1.2, "run": 3.0, "hp": 50.0, "dmg": 10.0, "detect": 16.0, "reach": 1.6, "radius": 0.32, "height": 1.75, "armor": 1.0, "hit": 0.85, "cd": 1.15, "stride": 1.25},
	"runner": {"walk": 2.0, "run": 5.0, "hp": 30.0, "dmg": 8.0, "detect": 20.0, "reach": 1.5, "radius": 0.28, "height": 1.7, "armor": 1.0, "hit": 0.55, "cd": 0.8, "stride": 1.9},
	"bloater": {"walk": 0.7, "run": 1.7, "hp": 170.0, "dmg": 18.0, "detect": 12.0, "reach": 1.9, "radius": 0.5, "height": 1.75, "armor": 1.0, "hit": 1.15, "cd": 1.5, "stride": 1.0},
	"mutant": {"walk": 1.0, "run": 3.8, "hp": 240.0, "dmg": 32.0, "detect": 22.0, "reach": 2.2, "radius": 0.48, "height": 2.15, "armor": 0.8, "hit": 1.1, "cd": 1.4, "stride": 1.8},
	"soldier": {"walk": 1.1, "run": 2.6, "hp": 110.0, "dmg": 14.0, "detect": 24.0, "reach": 1.6, "radius": 0.33, "height": 1.8, "armor": 0.6, "hit": 0.85, "cd": 1.1, "stride": 1.3},
	"boss": {"walk": 1.3, "run": 3.3, "hp": 750.0, "dmg": 26.0, "detect": 70.0, "reach": 2.5, "radius": 0.55, "height": 2.2, "armor": 0.8, "hit": 1.05, "cd": 1.6, "stride": 2.0},
}
const BOSS_SIZE := 1.26
const ALIASES := {"fast": "runner", "tank": "bloater"}
const PARTS := ["hips", "legL", "legR", "kneeL", "kneeR", "spine", "chest", "head", "jaw", "armL", "armR", "elbowL", "elbowR"]

static var pool_mesh: ArrayMesh

var kind := "normal"
var variant := 0
var move_speed := 1.2
var run_speed := 3.0
var max_hp := 50.0
var damage := 10.0
var hp := 50.0
var detect_range := 16.0
var attack_range := 1.6
var armor := 1.0
var hit_time := 0.85
var cooldown := 1.15
var stride := 1.25
var state := State.IDLE
var home := Vector3.ZERO
var patrol_target := Vector3.ZERO
var state_timer := 0.0
var attack_cd := 0.0
var attack_t := -1.0
var struck := false
var anim_t := 0.0
var active := false
var player
var pivots := {}
var meshes := {}
var eyes: MeshInstance3D
var visual: Node3D
var dims := {}
var dying := false
var die_t := 0.0
var death_type := 0
var die_from_y := 0.0
var cap_shape: CapsuleShape3D
var cap_node: CollisionShape3D
var blob: MeshInstance3D
var pool_decal: MeshInstance3D
var grave
var emerge_t := 0.0
var sees := false              # есть ли прямая видимость игрока
var see_t := 0.0
var last_seen := Vector3.ZERO  # где игрока видели в последний раз
var search_t := 0.0            # сколько ещё ищет игрока после потери, сек
var trail_pt := Vector3.ZERO   # последняя точка следа, до которой дошёл зомби
var trail_on := false          # идёт ли он сейчас по следу игрока
var alerted := false           # идёт проверять бегом
var last_headshot := false
var city                       # для обхода стен и входа в двери
var dodge_t := 0.0
var dodge_side := 1.0
var flinch := 0.0
var flinch_dir := 1.0
var knock := Vector3.ZERO
var limp := 1.0                # насколько приволакивает правую ногу
var reach := 1.0               # как высоко тянет руки
var head_tilt := 0.0
var twitch_t := 0.0
var twitch := 0.0
var skip := 0
# сеть: клиент не считает бой, а показывает зомби, которого ведёт хост
var puppet := false            # true — это копия на клиенте, управляется снимками
var slot := -1                 # номер в пуле: по нему хост и клиент узнают один и тот же объект
var net_target := Vector3.ZERO # куда хост прислал зомби
var net_yaw := 0.0
var last_shooter := 1          # кто убил: 1 — игрок на хосте, иначе id игрока-клиента
# увечья и падения
var severed := 0               # по 2 бита на конечность: 0 цела, 1 без нижней части, 2 вся
var limb_damage := [0.0, 0.0, 0.0, 0.0]
var crawling := false          # без ноги ползёт на руках
var down_t := -1.0             # >= 0 — сбит с ног и встаёт
var down_sign := 1.0           # 1 — на спину, -1 — лицом вниз
var burst := 0.0               # урон за последнее мгновение (дробь прилетает разом)
var burst_t := 0.0
var base_damage := 10.0
var die_side := 1.0
var die_vel := Vector3.ZERO    # импульс падающего тела
var die_air := 0.0             # высота подброшенного взрывом тела
var die_tilt := Vector3.ZERO
var ground_h := 0.0
var hit_flash := 0.0
var story := false             # пришёл по сюжету: исчезнув, не возвращается в волну
var raged := false
var _flash_shown := 0.0
var _stumps: Array = []


## Заранее строит все модели, чтобы во время боя не было задержек.
static func prewarm() -> void:
	for type_name in TYPES:
		for i in ZombieModel.variant_count(type_name):
			ZombieModel.get_model(type_name, i)


func _ready() -> void:
	add_to_group("zombies")
	city = get_tree().get_first_node_in_group("city")
	collision_layer = 2
	collision_mask = 1
	cap_node = CollisionShape3D.new()
	cap_shape = CapsuleShape3D.new()
	cap_shape.radius = 0.32
	cap_shape.height = 1.7
	cap_node.shape = cap_shape
	cap_node.position.y = 0.85
	add_child(cap_node)

	# вместо динамических теней — дешёвое пятно под ногами
	blob = MeshInstance3D.new()
	var bm := CylinderMesh.new()
	bm.top_radius = 0.5
	bm.bottom_radius = 0.5
	bm.height = 0.01
	bm.radial_segments = 18
	bm.rings = 1
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0, 0, 0, 0.38)
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blob.mesh = bm
	blob.material_override = bmat
	blob.position.y = 0.025
	blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(blob)

	_make_pool_mesh()
	pool_decal = MeshInstance3D.new()
	pool_decal.mesh = pool_mesh
	pool_decal.position.y = 0.035
	pool_decal.visible = false
	pool_decal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pool_decal)

	_build_skeleton()
	deactivate()


static func _make_pool_mesh() -> void:
	if pool_mesh != null:
		return
	var k := MeshKit.new()
	var col := Color(0.2, 0.0, 0.01)
	var pts := []
	for i in 20:
		var a := TAU * float(i) / 20.0
		var r := randf_range(0.55, 1.0)
		pts.append(Vector3(cos(a) * r, 0.0, sin(a) * r * 0.8))
	for i in 20:
		var p0: Vector3 = pts[i]
		var p1: Vector3 = pts[(i + 1) % 20]
		k.triangle(Vector3.ZERO, p0, p1, col, Vector3.UP)
	pool_mesh = k.build(MeshKit.material(0.15, 0.1))


# ---------- скелет и модель ----------

func _joint(parent: Node3D, part: String) -> Node3D:
	var n := Node3D.new()
	parent.add_child(n)
	pivots[part] = n
	var mi := MeshInstance3D.new()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(mi)
	meshes[part] = mi
	return n


func _build_skeleton() -> void:
	visual = Node3D.new()
	add_child(visual)
	var hips := _joint(visual, "hips")
	var leg_l := _joint(hips, "legL")
	var leg_r := _joint(hips, "legR")
	_joint(leg_l, "kneeL")
	_joint(leg_r, "kneeR")
	var spine := _joint(hips, "spine")
	var chest := _joint(spine, "chest")
	var head := _joint(chest, "head")
	_joint(head, "jaw")
	var arm_l := _joint(chest, "armL")
	var arm_r := _joint(chest, "armR")
	_joint(arm_l, "elbowL")
	_joint(arm_r, "elbowR")
	eyes = MeshInstance3D.new()
	eyes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	head.add_child(eyes)
	# мелкие детали головы вдали не видно — не тратим на них вызовы отрисовки
	meshes["jaw"].visibility_range_end = 18.0
	eyes.visibility_range_end = 45.0


func _apply_model() -> void:
	var model: Dictionary = ZombieModel.get_model(kind, variant)
	var parts: Dictionary = model["parts"]
	dims = model["dims"]
	for part in PARTS:
		var mi: MeshInstance3D = meshes[part]
		mi.mesh = parts[part]
	eyes.mesh = parts["eyes"]
	var hip: float = dims["hip"]
	var thigh: float = dims["thigh"]
	var leg_x: float = dims["leg_x"]
	var spine_h: float = dims["spine"]
	var chest_h: float = dims["chest"]
	var sh_x: float = dims["sh_x"]
	var upper: float = dims["upper"]
	var head_r: float = dims["head_r"]
	var neck: float = dims["neck"]
	pivots["hips"].position = Vector3(0, hip, 0)
	pivots["legL"].position = Vector3(-leg_x, 0, 0)
	pivots["legR"].position = Vector3(leg_x, 0, 0)
	pivots["kneeL"].position = Vector3(0, -thigh, 0)
	pivots["kneeR"].position = Vector3(0, -thigh, 0)
	pivots["spine"].position = Vector3(0, 0.05, 0)
	pivots["chest"].position = Vector3(0, spine_h, 0)
	pivots["head"].position = Vector3(0, chest_h + neck, -0.008)
	pivots["jaw"].position = Vector3(0, head_r * 0.5, -head_r * 0.1)
	pivots["armL"].position = Vector3(-sh_x, chest_h * 0.83, 0)
	pivots["armR"].position = Vector3(sh_x, chest_h * 0.83, 0)
	pivots["elbowL"].position = Vector3(0, -upper, 0)
	pivots["elbowR"].position = Vector3(0, -upper, 0)


func _reset_pose() -> void:
	for part in PARTS:
		var n: Node3D = pivots[part]
		n.rotation = Vector3.ZERO
		n.visible = true
	for st in _stumps:
		st.queue_free()
	_stumps.clear()
	severed = 0
	limb_damage = [0.0, 0.0, 0.0, 0.0]
	crawling = false
	down_t = -1.0
	burst = 0.0
	hit_flash = 0.0
	_set_flash(0.0)
	cap_node.rotation = Vector3.ZERO
	cap_node.position = Vector3(0, cap_shape.height * 0.5, 0)
	visual.rotation = Vector3.ZERO
	visual.position = Vector3.ZERO


func _configure(kind_name: String) -> void:
	kind = ALIASES.get(kind_name, kind_name)
	if not TYPES.has(kind):
		kind = "normal"
	var t: Dictionary = TYPES[kind]
	move_speed = t["walk"]
	run_speed = t["run"]
	max_hp = t["hp"]
	damage = t["dmg"] * SettingsScript.DIFFICULTY_DAMAGE[SettingsScript.difficulty]
	detect_range = t["detect"]
	attack_range = t["reach"]
	armor = t["armor"]
	hit_time = t["hit"]
	cooldown = t["cd"]
	stride = t["stride"]
	cap_shape.radius = t["radius"]
	cap_shape.height = t["height"]
	cap_node.position.y = cap_shape.height * 0.5
	blob.scale = Vector3.ONE * (cap_shape.radius * 2.0 / 0.6)
	scale = Vector3.ONE * (BOSS_SIZE if kind == "boss" else randf_range(0.95, 1.06))
	variant = randi() % ZombieModel.variant_count(kind)
	_apply_model()
	limp = randf_range(0.35, 1.0)
	reach = randf_range(0.5, 1.35)
	head_tilt = randf_range(-0.28, 0.28)


## Вызывается пулом зомби из zombie_spawner.gd. from_ground — вылезти из-под земли.
func activate(pos: Vector3, kind_name: String, from_ground: bool = true, night: bool = false) -> void:
	_configure(kind_name)
	if night:
		max_hp *= NIGHT_HP
		damage *= NIGHT_DMG
		move_speed *= NIGHT_SPEED
		run_speed *= NIGHT_SPEED
		scale *= NIGHT_SIZE
	base_damage = damage
	story = false
	raged = false
	_reset_pose()
	ground_h = Body.ground_height(pos)
	global_position = pos
	home = pos
	hp = max_hp
	velocity = Vector3.ZERO
	knock = Vector3.ZERO
	flinch = 0.0
	state = State.IDLE
	state_timer = randf_range(1.0, 4.0)
	attack_cd = 0.0
	attack_t = -1.0
	sees = false
	see_t = 0.0
	alerted = false
	anim_t = randf() * 10.0
	active = true
	dying = false
	visible = true
	blob.visible = true
	pool_decal.visible = false
	collision_layer = 2
	set_physics_process(true)
	if from_ground:
		_begin_emerge()


func deactivate() -> void:
	active = false
	dying = false
	visible = false
	collision_layer = 0
	velocity = Vector3.ZERO
	set_physics_process(false)
	_reset_pose()
	pool_decal.visible = false


# ---------- вылезание из-под земли ----------

func _begin_emerge() -> void:
	state = State.EMERGE
	emerge_t = 0.0
	blob.visible = false
	var p = get_tree().get_first_node_in_group("player")
	if p != null:
		var d: Vector3 = p.global_position - global_position
		rotation.y = atan2(-d.x, -d.z)
	if grave == null:
		grave = GraveScript.new()
		get_parent().add_child(grave)
	grave.start(Vector3(global_position.x, 0.02, global_position.z), EMERGE_TIME)
	get_tree().call_group("fx", "dig", global_position)
	_emerge_pose(0.0)


## Высота тела над землёй по времени: сначала руки, потом голова, потом всё остальное.
func _emerge_height(t: float) -> float:
	var hip: float = dims["hip"]
	var top: float = hip + 0.05 + float(dims["spine"]) + float(dims["chest"]) + float(dims["neck"]) + float(dims["head_r"]) * 2.1
	var hands: float = hip + 0.05 + float(dims["spine"]) + float(dims["chest"]) * 0.83 + float(dims["upper"]) + float(dims["fore"]) + float(dims["arm_r"]) * 3.0
	var times := [0.0, 0.45, 0.95, 1.55, 2.1, 2.45, EMERGE_TIME]
	var ys := [-hands - 0.1, -hands + 0.34, -hands + 0.46, -top + 0.42, -hip - 0.04, -hip * 0.42, 0.0]
	for i in range(1, times.size()):
		if t <= times[i]:
			var k := smoothstep(times[i - 1], times[i], t)
			return lerpf(ys[i - 1], ys[i], k)
	return 0.0


func _emerge_pose(t: float) -> void:
	var y := _emerge_height(t)
	var shake := 0.022 if t < 1.6 else 0.0
	visual.position = Vector3(sin(t * 37.0) * shake, y, cos(t * 29.0) * shake)
	# капсула попаданий поднимается вместе с телом
	cap_node.position.y = cap_shape.height * 0.5 + y
	var claw := sin(t * 14.0)
	var reach_up := 1.0 - smoothstep(0.85, 1.55, t)
	var push := smoothstep(0.85, 1.55, t) * (1.0 - smoothstep(2.25, 2.7, t))
	var stand := smoothstep(2.25, 2.75, t)
	for s in [["armL", "elbowL", -1.0], ["armR", "elbowR", 1.0]]:
		var side: float = s[2]
		var arm: Node3D = pivots[s[0]]
		var elbow: Node3D = pivots[s[1]]
		var a_x := reach_up * (PI - 0.2 + claw * side * 0.3) + push * 0.75 + stand * 0.9
		var a_z := side * (reach_up * 0.18 + push * 0.6 + stand * 0.1)
		var e_x := reach_up * (0.35 + 0.35 * sin(t * 11.0 + side)) + push * (1.15 - 0.8 * smoothstep(1.7, 2.3, t)) + stand * 0.35
		arm.rotation = Vector3(a_x, 0, a_z)
		elbow.rotation = Vector3(e_x, 0, 0)
	var bend := push * 0.6
	pivots["spine"].rotation = Vector3(-bend * 0.6, sin(t * 7.0) * 0.12 * reach_up, sin(t * 9.0) * 0.1)
	pivots["chest"].rotation = Vector3(-bend * 0.4, 0, 0)
	var roar := smoothstep(2.3, 2.55, t) * (1.0 - smoothstep(2.65, EMERGE_TIME, t))
	pivots["head"].rotation = Vector3(reach_up * 0.45 + push * 0.35 + roar * 0.45, sin(t * 5.0) * 0.35 * push, head_tilt + sin(t * 12.0) * 0.12)
	pivots["jaw"].rotation = Vector3(-(0.2 + absf(sin(t * 8.0)) * 0.25 + roar * 0.55), 0, 0)
	# правая нога шагает из ямы
	var step := smoothstep(1.9, 2.3, t) * (1.0 - smoothstep(2.35, EMERGE_TIME, t))
	pivots["legR"].rotation = Vector3(step * 1.45, 0, 0)
	pivots["kneeR"].rotation = Vector3(-step * 1.75, 0, 0)
	pivots["legL"].rotation = Vector3(-step * 0.2, 0, 0)


func _emerge_process(delta: float) -> void:
	emerge_t += delta
	_emerge_pose(emerge_t)
	if emerge_t >= EMERGE_TIME:
		state = State.PATROL
		alerted = true
		if player != null:
			patrol_target = player.global_position
		cap_node.position.y = cap_shape.height * 0.5
		visual.position = Vector3.ZERO
		blob.visible = true
		get_tree().call_group("fx", "voice", global_position, 1.0)


# ---------- урон и смерть ----------

## Мутант и главврач: тяжёлые, не падают и не теряют ноги.
func is_giant() -> bool:
	return kind == "mutant" or kind == "boss"


func hp_fraction() -> float:
	return clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)


## Раненый главврач ускоряется и бьёт чаще.
func enrage() -> void:
	if raged:
		return
	raged = true
	run_speed *= 1.3
	move_speed *= 1.3
	cooldown *= 0.7
	get_tree().call_group("fx", "voice", global_position, 0.5)


## Попадание пули или взрыв. Возвращает true, если зомби погиб (тогда он падает на землю).
## shooter — id игрока, который стрелял (1 — игрок на этом компьютере).
## source — откуда прилетело: камера стрелка или центр взрыва.
func take_hit(amount: float, at: Vector3 = Vector3.ZERO, head_mult: float = 2.5, shooter: int = 1, source: Vector3 = Vector3.ZERO) -> bool:
	if not active:
		return false
	var blast := at == Vector3.ZERO and source != Vector3.ZERO
	var dir := Vector3.ZERO
	if source != Vector3.ZERO:
		dir = ((global_position + Vector3(0, 0.9, 0) if blast else at) - source).normalized()
	var part := -1
	if at != Vector3.ZERO and dir != Vector3.ZERO:
		part = Body.hit_part(pivots, dims, severed, at, dir, scale.x)
	# попадание на уровне головы наносит больше урона; у лежащего голова — где она есть
	var head: Node3D = pivots["head"]
	if crawling or down_t >= 0.0:
		last_headshot = part == -2
	else:
		last_headshot = at != Vector3.ZERO and at.y > head.global_position.y - 0.04
	flinch = 1.0
	flinch_dir = 1.0 if randf() < 0.5 else -1.0
	hit_flash = 1.0
	if at != Vector3.ZERO:
		get_tree().call_group("fx", "blood", at, last_headshot, dir)
	if puppet:
		# клиент: урон считает хост; здесь — кровь, отдача и подсказка, убит ли зомби
		Netlink.node.send_hit(slot, amount, at, head_mult, source)
		var raw := amount * (head_mult if last_headshot else 1.0)
		return raw * armor >= hp
	last_shooter = shooter
	var plain := amount * armor
	if last_headshot:
		amount *= head_mult
	hp -= amount * armor
	if at != Vector3.ZERO and not last_headshot and part >= 0:
		_damage_limb(part, plain, dir)
	if dir != Vector3.ZERO:
		var away := Vector3(dir.x, 0.0, dir.z).normalized()
		knock = away * clampf(amount * 0.03, 0.4, 2.2) * armor
	if burst_t <= 0.0:
		burst = 0.0
	burst_t = 0.1
	burst += amount * armor
	if hp <= 0.0:
		get_tree().call_group("fx", "voice", global_position, 1.3)
		died.emit(self)
		_start_dying(-1, dir, blast)
		return true
	var heavy := is_giant() or kind == "bloater"
	var knocked := blast and plain > 12.0 or burst >= maxf(35.0, max_hp * 0.55)
	if knocked and not heavy and not crawling and down_t < 0.0 and state != State.EMERGE:
		_knock_down(dir)
	# ранили: бежим туда, откуда стреляли
	if state != State.ATTACK and state != State.EMERGE and player != null:
		state = State.PATROL
		patrol_target = player.global_position
		alerted = true
	return false


# ---------- увечья ----------

## part — номер конечности * 2 + (1, если попали в нижнюю половину).
func _damage_limb(part: int, amount: float, dir: Vector3) -> void:
	if kind == "boss":
		return
	var i := part >> 1
	var lower := part & 1
	var leg := i >= 2
	# толстые и тяжёлые ноги не отрываются
	if leg and (kind == "bloater" or is_giant()):
		return
	limb_damage[i] += amount
	var need := max_hp * (0.4 if leg else 0.35) * (1.5 if kind == "mutant" else 1.0)
	if limb_damage[i] < need:
		return
	limb_damage[i] = 0.0
	sever(i, 1 if lower == 1 else 2, dir)


## Отрывает конечность: прячет её, ставит культю и запускает отлетевший кусок.
func sever(i: int, level: int, dir: Vector3 = Vector3.ZERO) -> void:
	var old := (severed >> (i * 2)) & 3
	if level <= old:
		return
	var upper_name: String = Body.LIMBS[i][0]
	var lower_name: String = Body.LIMBS[i][1]
	var joint: Node3D = pivots[lower_name if level == 1 else upper_name]
	var pieces := []
	if joint.visible:
		if level == 1:
			pieces.append([meshes[lower_name].mesh, Transform3D.IDENTITY])
		else:
			pieces.append([meshes[upper_name].mesh, Transform3D.IDENTITY])
			if old == 0:
				pieces.append([meshes[lower_name].mesh, pivots[lower_name].transform])
	var xf := joint.global_transform
	joint.visible = false
	severed = (severed & ~(3 << (i * 2))) | (level << (i * 2))
	var arm := i < 2
	var r: float = float(dims["arm_r"]) * 1.15 if arm else float(dims["leg_r"]) * 1.05
	if kind == "mutant" and i == 0:
		r *= 1.7
	var stump := MeshInstance3D.new()
	stump.mesh = Body.stump_mesh()
	stump.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	joint.get_parent().add_child(stump)
	stump.position = joint.position
	stump.scale = Vector3.ONE * r
	_stumps.append(stump)
	if not pieces.is_empty():
		var fling := Vector3(dir.x, 0.0, dir.z) * randf_range(1.5, 3.5)
		fling += Vector3(randf_range(-1.0, 1.0), randf_range(1.5, 3.5), randf_range(-1.0, 1.0))
		var ln: float = float(dims["upper"]) if arm else float(dims["thigh"])
		get_tree().call_group("fx", "gib", pieces, xf, fling, ln * (0.9 if level == 2 else 0.45))
		get_tree().call_group("fx", "headburst", xf.origin)
	_apply_wounds()


func has_leg_wound() -> bool:
	return (severed >> 4) != 0


func arms_lost() -> int:
	return (1 if (severed & 3) != 0 else 0) + (1 if ((severed >> 2) & 3) != 0 else 0)


func _apply_wounds() -> void:
	var lost := arms_lost()
	var mult := 1.0 if lost == 0 else (0.75 if lost == 1 else 0.6)
	if has_leg_wound() and not crawling:
		_start_crawl()
	damage = base_damage * mult * (0.7 if crawling else 1.0)


func _start_crawl() -> void:
	crawling = true
	down_t = -1.0
	# подстрелили ноги, пока вылезал: выбирается сразу ползком
	if state == State.EMERGE:
		state = State.PATROL
		alerted = true
		if player != null:
			patrol_target = player.global_position
	var t: Dictionary = TYPES[kind]
	move_speed *= 0.5
	run_speed = minf(run_speed * 0.4, 1.7)
	stride = 0.9
	attack_range = minf(float(t["reach"]), 1.35)
	# тело лежит: капсула попаданий тоже горизонтальна
	cap_shape.radius = 0.3
	cap_shape.height = 1.4
	cap_node.rotation = Vector3(PI * 0.5, 0, 0)
	cap_node.position = Vector3(0, 0.3, -0.05)
	blob.visible = true


## Сбивает с ног: от дроби или взрыва зомби падает, лежит и поднимается.
func _knock_down(dir: Vector3) -> void:
	down_t = 0.0
	attack_t = -1.0
	var fwd := -global_transform.basis.z
	down_sign = -1.0 if dir.dot(fwd) > 0.3 else 1.0
	cap_node.rotation = Vector3(PI * 0.5, 0, 0)
	cap_node.position = Vector3(0, cap_shape.radius, 0.55 * down_sign)


func _stand_up() -> void:
	down_t = -1.0
	cap_node.rotation = Vector3.ZERO
	cap_node.position = Vector3(0, cap_shape.height * 0.5, 0)
	visual.rotation = Vector3.ZERO


func _down_anim(delta: float) -> void:
	down_t += delta
	if down_t >= DOWN_TIME:
		_stand_up()
		return
	var fall := clampf(down_t / 0.35, 0.0, 1.0)
	fall *= fall
	var up := smoothstep(1.15, DOWN_TIME, down_t)
	var k := fall * (1.0 - up)
	var w := minf(1.0, 10.0 * delta)
	# встаёт через присед
	var crouch := sin(up * PI)
	var hip: float = dims["hip"]
	visual.rotation = Vector3(down_sign * k * PI * 0.5, 0, 0)
	visual.position = Vector3(0, ground_h + (float(dims["cd"]) + 0.03) * k - crouch * hip * 0.28, 0)
	_bend("legL", Vector3(0.25 * k + crouch * 1.3, 0, -0.12), w)
	_bend("legR", Vector3(0.05 * k + crouch * 0.6, 0, 0.14), w)
	_bend("kneeL", Vector3(-0.4 * k - crouch * 2.0, 0, 0), w)
	_bend("kneeR", Vector3(-0.15 * k - crouch * 1.4, 0, 0), w)
	var flail := 1.0 - smoothstep(0.3, 0.9, down_t)
	_bend("armL", Vector3(1.9 * flail + 0.9 * crouch + 0.2, 0, -0.8 * k), w)
	_bend("armR", Vector3(1.6 * flail + 0.7 * crouch + 0.2, 0, 0.8 * k), w)
	_bend("elbowL", Vector3(0.4 + crouch * 0.6, 0, 0), w)
	_bend("elbowR", Vector3(0.5 + crouch * 0.4, 0, 0), w)
	_bend("spine", Vector3(-crouch * 0.55, 0, 0), w)
	_bend("chest", Vector3(-crouch * 0.3, 0, 0), w)
	_bend("head", Vector3(crouch * 0.5 - 0.15 * k * down_sign, sin(down_t * 5.0) * 0.3 * up, head_tilt), w)
	_bend("jaw", Vector3(-0.35, 0, 0), w)


func _set_flash(v: float) -> void:
	if is_equal_approx(v, _flash_shown):
		return
	_flash_shown = v
	for part in PARTS:
		meshes[part].set_instance_shader_parameter("flash", v)


func _start_dying(type: int = -1, dir: Vector3 = Vector3.ZERO, blast: bool = false) -> void:
	var was_down := down_t >= 0.0
	active = false
	dying = true
	die_t = 0.0
	die_from_y = visual.position.y
	die_air = 0.0
	die_tilt = visual.rotation
	die_side = 1.0 if randf() < 0.5 else -1.0
	die_vel = Vector3.ZERO
	# тело падает туда, куда толкнула пуля
	if type < 0:
		if crawling or was_down:
			type = 4
		elif blast:
			type = 5
		elif dir == Vector3.ZERO:
			type = randi() % 4
		else:
			var front := dir.dot(-global_transform.basis.z)
			if front < -0.5:
				type = 0 if randf() < 0.6 else 3
			elif front > 0.5:
				type = 1
			else:
				type = 2
				die_side = signf(dir.dot(global_transform.basis.x))
	death_type = type
	var flat := Vector3(dir.x, 0.0, dir.z).normalized()
	if type == 5:
		die_vel = flat * randf_range(3.5, 5.5) + Vector3(0, randf_range(3.5, 5.0), 0)
		down_sign = -1.0 if flat.dot(-global_transform.basis.z) > 0.0 else 1.0
		if not puppet and kind != "boss":
			var order := [0, 1, 2, 3]
			order.shuffle()
			for n in randi_range(1, 3):
				sever(order[n], randi_range(1, 2), flat)
	elif type != 4:
		die_vel = flat * 1.6
	collision_layer = 0  # мёртвое тело не блокирует и не ловит пули
	velocity = Vector3.ZERO
	if last_headshot and not is_giant() and randf() < 0.6:
		var head: Node3D = pivots["head"]
		var at: Vector3 = head.global_position + Vector3(0, 0.12, 0)
		head.visible = false
		get_tree().call_group("fx", "headburst", at)


func _bend(part: String, rot: Vector3, w: float) -> void:
	var n: Node3D = pivots[part]
	n.rotation = n.rotation.lerp(rot, w)


## Падение: колени подгибаются, тело заваливается, растекается лужа, потом уходит в землю.
func _die_anim(delta: float) -> void:
	die_t += delta
	var w := minf(1.0, 9.0 * delta)
	var buckle := clampf(die_t / 0.35, 0.0, 1.0)
	var k := clampf((die_t - 0.12) / 0.65, 0.0, 1.0)
	var fall := k * k
	if die_t > 0.77 and die_t < 1.05:
		fall = 1.0 - sin((die_t - 0.77) / 0.28 * PI) * 0.045
	var hip: float = dims["hip"]
	var thick: float = float(dims["cd"]) + 0.03
	var tilt := Vector3.ZERO
	var drop := 0.0
	# инерция: тело проезжает по земле или летит от взрыва
	if die_vel != Vector3.ZERO:
		move_and_collide(Vector3(die_vel.x, 0.0, die_vel.z) * delta)
		if death_type == 5:
			die_vel.y -= 14.0 * delta
			die_air += die_vel.y * delta
			if die_air <= 0.0 and die_vel.y < 0.0:
				die_air = 0.0
				die_vel = Vector3(die_vel.x * 0.3, 0.0, die_vel.z * 0.3)
				get_tree().call_group("fx", "splat", global_position, 0.7)
		die_vel.x = lerpf(die_vel.x, 0.0, minf(1.0, (0.6 if die_air > 0.0 else 6.0) * delta))
		die_vel.z = lerpf(die_vel.z, 0.0, minf(1.0, (0.6 if die_air > 0.0 else 6.0) * delta))
	match death_type:
		0:  # навзничь
			tilt.x = fall * PI * 0.5
			_bend("legL", Vector3(0.25, 0, -0.14), w)
			_bend("kneeL", Vector3(-0.5, 0, 0), w)
			_bend("legR", Vector3(-0.05, 0, 0.18), w)
			_bend("kneeR", Vector3(-0.12, 0, 0), w)
			_bend("armL", Vector3(2.5, 0, -0.75), w * 0.6)
			_bend("armR", Vector3(1.9, 0, 1.1), w * 0.6)
			_bend("head", Vector3(-0.2, 0.5, head_tilt), w)
		1:  # лицом вниз: сначала на колени
			tilt.x = -fall * PI * 0.5
			drop = -buckle * (1.0 - k) * hip * 0.3
			var bent := buckle * (1.0 - k)
			_bend("kneeL", Vector3(-bent * 1.6 - 0.15, 0, 0), w)
			_bend("kneeR", Vector3(-bent * 1.3 - 0.4 * k, 0, 0), w)
			_bend("legL", Vector3(bent * 0.8, 0, -0.1), w)
			_bend("legR", Vector3(bent * 0.6, 0, 0.14), w)
			_bend("armL", Vector3(2.8, 0, -0.35), w * 0.5)
			_bend("armR", Vector3(0.3, 0, 0.45), w * 0.5)
			_bend("elbowL", Vector3(0.7, 0, 0), w)
			_bend("head", Vector3(0.35, -0.9, 0), w)
		2:  # на бок
			var side := die_side
			tilt.z = -side * fall * PI * 0.5
			thick = float(dims["sh_x"]) * 0.8
			_bend("legL", Vector3(0.75, 0, 0), w)
			_bend("kneeL", Vector3(-1.2, 0, 0), w)
			_bend("legR", Vector3(0.2, 0, 0), w)
			_bend("kneeR", Vector3(-0.45, 0, 0), w)
			_bend("armL", Vector3(1.2, 0, -0.2), w)
			_bend("armR", Vector3(0.7, 0, 0.3), w)
			_bend("spine", Vector3(-0.3, 0, 0), w)
			_bend("head", Vector3(-0.1, 0, side * 0.4), w)
		4:  # уже лежит или ползёт: обмякает
			tilt = die_tilt
			if not crawling:
				tilt.x = down_sign * PI * 0.5
			fall = 1.0
			thick = 0.0 if crawling else thick
			var hips: Node3D = pivots["hips"]
			if crawling:
				hips.position.y = lerpf(hips.position.y, 0.17, w)
				_bend("hips", Vector3(-PI * 0.5, 0, die_side * 0.15), w)
				_bend("spine", Vector3.ZERO, w)
				_bend("chest", Vector3.ZERO, w)
			_bend("armL", Vector3(2.4, 0, -0.8), w * 0.6)
			_bend("armR", Vector3(1.4, 0, 0.9), w * 0.6)
			_bend("head", Vector3(0.1, die_side * 0.8, 0), w * 0.6)
		5:  # взрывом: кувырок в воздухе
			fall = 1.0 if die_air <= 0.0 and die_t > 0.2 else clampf(die_t / 0.55, 0.0, 1.0)
			tilt.x = down_sign * fall * PI * 0.5
			var loose := 1.0 - fall
			_bend("armL", Vector3(2.2 + loose, 0, -1.2), w * 0.5)
			_bend("armR", Vector3(1.6 + loose, 0, 1.3), w * 0.5)
			_bend("legL", Vector3(0.5 * loose + 0.1, 0, -0.35), w * 0.6)
			_bend("legR", Vector3(-0.4 * loose, 0, 0.3), w * 0.6)
			_bend("kneeL", Vector3(-1.0 * loose - 0.15, 0, 0), w * 0.6)
			_bend("kneeR", Vector3(-0.3, 0, 0), w * 0.6)
		_:  # оседает и заваливается назад
			drop = -buckle * (1.0 - fall) * hip * 0.45
			tilt.x = fall * PI * 0.5
			var fold := buckle * (1.0 - fall)
			_bend("legL", Vector3(fold * 1.4 + 0.1, 0, -0.2), w)
			_bend("legR", Vector3(fold * 1.1, 0, 0.12), w)
			_bend("kneeL", Vector3(-fold * 2.0 - 0.3, 0, 0), w)
			_bend("kneeR", Vector3(-fold * 1.7, 0, 0), w)
			_bend("armL", Vector3(0.5, 0, -1.3), w * 0.7)
			_bend("armR", Vector3(0.8, 0, 0.6), w * 0.7)
			_bend("spine", Vector3(-fold * 0.5, 0, 0), w)
			_bend("head", Vector3(-fold * 0.6, -0.4, 0.2), w)
	_bend("jaw", Vector3(-0.45, 0, 0), w)
	visual.rotation = tilt
	var lift := thick * fall
	var rise := lerpf(die_from_y - ground_h, 0.0, clampf(die_t / 0.5, 0.0, 1.0))
	if die_t > 5.0:
		lift -= (die_t - 5.0) * 0.32
	var base := ground_h
	if death_type == 4:
		rise = lerpf(die_from_y, ground_h, clampf(die_t / 0.3, 0.0, 1.0))
		base = 0.0
	visual.position = Vector3(0, base + rise + drop + lift + die_air, 0)
	blob.visible = die_t < 0.3
	# лужа крови под телом
	if die_t > 0.7:
		var grow := clampf((die_t - 0.7) / 2.2, 0.0, 1.0)
		var size := (0.3 + 0.75 * sqrt(grow)) * (1.4 if is_giant() or kind == "bloater" else 1.0)
		if die_t > 5.6:
			size *= maxf(0.05, 1.0 - (die_t - 5.6) / 1.0)
		var back := 1.0 if death_type == 0 or death_type == 3 else (-1.0 if death_type == 1 else 0.0)
		if death_type == 5:
			back = down_sign
		elif death_type == 4:
			back = -0.3 if crawling else down_sign
		pool_decal.visible = true
		pool_decal.position = Vector3(0, (ground_h + 0.008) / scale.y, back * hip * 1.05)
		pool_decal.scale = Vector3(size, 1.0, size)
	if die_t > 6.6:
		deactivate()


## Звук: зомби поблизости поворачивает к источнику, если не в бою.
## Громкий звук (выстрел, взрыв) или далёкий — зомби бежит; тихий — идёт шагом.
func hear_sound(pos: Vector3, radius: float = HEAR_RANGE, loud: bool = false) -> void:
	if not active or dying or state == State.CHASE or state == State.ATTACK or state == State.EMERGE:
		return
	var d := Vector2(global_position.x - pos.x, global_position.z - pos.z).length()
	if d >= radius:
		return
	patrol_target = pos
	state = State.PATROL
	alerted = loud or d > 12.0


# ---------- поведение ----------

func _physics_process(delta: float) -> void:
	if hit_flash > 0.0 or _flash_shown > 0.0:
		hit_flash = maxf(0.0, hit_flash - delta * 7.0)
		_set_flash(snappedf(hit_flash, 0.1))
	burst_t -= delta
	ground_h = lerpf(ground_h, Body.ground_height(global_position), minf(1.0, 10.0 * delta))
	if dying:
		_die_anim(delta)
		return
	if puppet:
		if active:
			_puppet_process(delta)
		return
	if not active:
		return
	if player == null or not is_instance_valid(player):
		player = get_tree().get_first_node_in_group("player")
		if player == null:
			return
	if state == State.EMERGE:
		_emerge_process(delta)
		return

	if is_on_floor():
		velocity.y = 0.0
	else:
		velocity.y -= GRAVITY * delta

	if down_t >= 0.0:
		knock = knock.lerp(Vector3.ZERO, minf(1.0, 5.0 * delta))
		velocity.x = knock.x
		velocity.z = knock.z
		move_and_slide()
		flinch = maxf(0.0, flinch - delta * 4.0)
		_down_anim(delta)
		return

	attack_cd = maxf(0.0, attack_cd - delta)
	var to_p: Vector3 = player.global_position - global_position
	to_p.y = 0.0
	var dist := to_p.length()
	# луч зрения проверяем несколько раз в секунду, а не каждый кадр
	see_t -= delta
	if see_t <= 0.0:
		see_t = randf_range(0.2, 0.3)
		# пригнувшись игрок заметен вдвое хуже: укрытие и тихая ходьба работают
		var sneak := 0.5 if player.crouching else 1.0
		sees = dist < detect_range * sneak and not player.concealed and _can_see()
		if sees:
			last_seen = player.global_position
			search_t = 0.0
	_update_state(dist)
	search_t = maxf(0.0, search_t - delta)

	var move_dir := Vector3.ZERO
	var speed := 0.0
	match state:
		State.IDLE:
			state_timer -= delta
			if state_timer <= 0.0:
				_pick_patrol()
				state = State.PATROL
		State.PATROL:
			var to_t: Vector3 = patrol_target - global_position
			to_t.y = 0.0
			if to_t.length() < 0.7:
				if search_t > 0.0:
					_search_next()   # ещё ищет: идёт дальше по следам
				else:
					state = State.IDLE
					alerted = false
					state_timer = randf_range(2.0, 5.0)
			else:
				move_dir = _towards(patrol_target)
				speed = run_speed if alerted else move_speed
		State.CHASE:
			move_dir = _towards(player.global_position)
			speed = run_speed
		State.ATTACK:
			rotation.y = lerp_angle(rotation.y, atan2(-to_p.x, -to_p.z), 8.0 * delta)
			if attack_t < 0.0 and attack_cd <= 0.0 and dist < attack_range * 1.3:
				attack_t = 0.0
				struck = false
				attack_cd = cooldown

	# урон наносится в момент самого удара, а не в начале замаха
	if attack_t >= 0.0:
		attack_t += delta / hit_time
		speed = 0.0
		if not struck and attack_t >= 0.55:
			struck = true
			if dist < attack_range * 1.4 and player.has_method("take_damage"):
				player.take_damage(damage)
		if attack_t >= 1.0:
			attack_t = -1.0

	dodge_t -= delta
	if dodge_t > 0.0:
		move_dir = move_dir.rotated(Vector3.UP, 1.3 * dodge_side)
	knock = knock.lerp(Vector3.ZERO, minf(1.0, 8.0 * delta))
	velocity.x = move_dir.x * speed * (1.0 - flinch * 0.6) + knock.x
	velocity.z = move_dir.z * speed * (1.0 - flinch * 0.6) + knock.z
	if move_dir.length() > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(-move_dir.x, -move_dir.z), 6.0 * delta)
	move_and_slide()
	if speed > 0.1 and dodge_t <= -0.4 and get_real_velocity().length() < speed * 0.3:
		dodge_t = 0.7
		dodge_side = 1.0 if randf() < 0.5 else -1.0
	flinch = maxf(0.0, flinch - delta * 4.0)
	# дальние зомби анимируются через кадр
	skip += 1
	if dist < 35.0 or skip % 2 == 0:
		_animate(delta if dist < 35.0 else delta * 2.0, speed)


# ---------- сеть: зомби на клиенте ----------

## Снимок зомби для клиента. Индексы: 0 слот, 1 жив, 2 падает, 3 вид, 4 позиция, 5 поворот,
## 6 состояние, 7 здоровье, 8 замах, 9 вздрагивание, 10 внешность, 11 хромота, 12 руки,
## 13 наклон головы, 14 размер, 15 как падает, 16 оторванные конечности, 17 сбит с ног, 18 куда упал.
func net_pack() -> Array:
	return [slot, active or dying, dying, kind, global_position, rotation.y, int(state), hp,
			attack_t, flinch, variant, limp, reach, head_tilt, scale.x, death_type, severed, down_t, down_sign]


## Клиент: применяет снимок хоста. Новый зомби в этом слоте получает внешность как у хоста.
func net_apply(e: Array) -> void:
	puppet = true
	var on: bool = e[1]
	var is_dying: bool = e[2]
	if not on:
		if active or dying:
			deactivate()
		return
	if is_dying:
		if not dying:
			if not active:
				_spawn_puppet(e)   # сначала поднимаем модель: без неё нечего ронять
			_apply_severed(e[16])
			down_sign = e[18]
			_start_dying(e[15])
		return
	if not active or dying:
		_spawn_puppet(e)
		return
	_apply_severed(e[16])
	if float(e[17]) >= 0.0 and down_t < 0.0:
		_knock_down(Vector3.ZERO)
		down_sign = e[18]
		down_t = e[17]
	net_target = e[4]
	net_yaw = e[5]
	hp = e[7]
	attack_t = e[8]
	flinch = e[9]
	var st: int = e[6]
	if st == State.EMERGE:
		if state != State.EMERGE:
			_begin_emerge()
	else:
		state = st


func _spawn_puppet(e: Array) -> void:
	puppet = true
	_configure(e[3])
	variant = e[10]
	limp = e[11]
	reach = e[12]
	head_tilt = e[13]
	scale = Vector3.ONE * float(e[14])
	_apply_model()
	_reset_pose()
	global_position = e[4]
	net_target = e[4]
	net_yaw = e[5]
	rotation.y = net_yaw
	velocity = Vector3.ZERO
	knock = Vector3.ZERO
	flinch = 0.0
	attack_t = -1.0
	hp = e[7]
	active = true
	dying = false
	visible = true
	blob.visible = true
	pool_decal.visible = false
	collision_layer = 2
	set_physics_process(true)
	state = e[6]
	base_damage = damage
	ground_h = Body.ground_height(global_position)
	_apply_severed(e[16])
	if state == State.EMERGE:
		_begin_emerge()


func _apply_severed(mask: int) -> void:
	for i in 4:
		var level := (mask >> (i * 2)) & 3
		if level > 0:
			sever(i, level)


## Клиент: зомби движется к позиции из снимка; анимация — по фактической скорости.
func _puppet_process(delta: float) -> void:
	if state == State.EMERGE:
		emerge_t += delta
		_emerge_pose(emerge_t)
		return
	var before := global_position
	global_position = before.lerp(net_target, minf(1.0, 12.0 * delta))
	var v := (global_position - before) / maxf(delta, 0.0001)
	rotation.y = lerp_angle(rotation.y, net_yaw, minf(1.0, 10.0 * delta))
	flinch = maxf(0.0, flinch - delta * 4.0)
	if down_t >= 0.0:
		_down_anim(delta)
		return
	_animate(delta, Vector2(v.x, v.z).length())


## Направление к цели с учётом стен открытых домов.
func _towards(target: Vector3) -> Vector3:
	var point := target
	if city:
		point = city.route(global_position, target)
	var dir := point - global_position
	dir.y = 0.0
	return dir.normalized()


func _update_state(dist: float) -> void:
	if sees and state == State.ATTACK and dist < attack_range * 1.4:
		return
	if sees and dist < attack_range:
		state = State.ATTACK
	elif sees:
		state = State.CHASE
	elif state == State.CHASE or state == State.ATTACK:
		# цель скрылась: идём туда, где видели в последний раз, и потом ищем по следам
		state = State.PATROL
		patrol_target = last_seen
		alerted = true
		search_t = 14.0
		trail_on = false


func _can_see() -> bool:
	var from := global_position + Vector3(0, 0.55 if crawling else 1.5, 0)
	var to: Vector3 = player.global_position + Vector3(0, 1.2, 0)
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or hit["collider"] == player


## Поиск по следам: зомби идёт по следу игрока шаг за шагом, к ближайшей ещё не пройденной точке.
## Если следа рядом нет, ходит вокруг места, где игрока видели в последний раз.
func _search_next() -> void:
	alerted = false
	var trail: Array = player.tracks
	var start := trail.find(trail_pt) if trail_on else -1
	for i in range(start + 1, trail.size()):
		var pt: Vector3 = trail[i]
		var d := Vector2(pt.x - global_position.x, pt.z - global_position.z).length()
		if d > 1.5 and d < 14.0:
			trail_pt = pt
			trail_on = true
			patrol_target = pt
			return
	trail_on = false
	patrol_target = last_seen + Vector3(randf_range(-5.0, 5.0), 0.0, randf_range(-5.0, 5.0))


func _pick_patrol() -> void:
	patrol_target = home + Vector3(randf_range(-6.0, 6.0), 0.0, randf_range(-6.0, 6.0))


# ---------- анимации ----------

## Ползёт на руках: тело у земли, ноги волочатся, руки подтягивают по очереди.
func _animate_crawl(delta: float, speed: float) -> void:
	var moving := speed > 0.1
	anim_t += delta * (speed / stride * TAU if moving else 1.4)
	var w := minf(1.0, 9.0 * delta)
	var s := sin(anim_t) if moving else sin(anim_t) * 0.12
	var c := cos(anim_t) if moving else 0.0
	var arm_l := Vector3(1.65 + s * 0.75, 0, -0.5)
	var arm_r := Vector3(1.65 - s * 0.75, 0, 0.5)
	var elbow_l := 0.45 + maxf(0.0, -c) * 0.7
	var elbow_r := 0.45 + maxf(0.0, c) * 0.7
	var head := Vector3(1.05, sin(anim_t * 0.37) * 0.25, head_tilt)
	var chest := Vector3(0.15, -s * 0.16, -s * 0.12)
	var jaw := -0.3 - maxf(0.0, sin(anim_t * 0.6)) * 0.2
	if attack_t >= 0.0:
		var up := smoothstep(0.0, 0.4, attack_t) * (1.0 - smoothstep(0.42, 0.56, attack_t))
		var down := smoothstep(0.42, 0.56, attack_t) * (1.0 - smoothstep(0.7, 1.0, attack_t))
		arm_r = Vector3(1.6 + up * 1.4 - down * 0.5, 0, 0.3)
		elbow_r = 0.3 + up * 0.8
		chest.x += up * 0.35 - down * 0.1
		head.x += up * 0.2 - down * 0.35
		jaw = -0.2 - up * 0.6
		w = minf(1.0, 20.0 * delta)
	if flinch > 0.0:
		var f := flinch * flinch
		chest.x += f * 0.25
		head.x += f * 0.3
	var hips: Node3D = pivots["hips"]
	hips.position.y = lerpf(hips.position.y, 0.19 + absf(s) * 0.03, w)
	visual.rotation = Vector3.ZERO
	visual.position = Vector3(0, ground_h, 0)
	_bend("hips", Vector3(-1.35, s * 0.1, s * 0.08), w)
	_bend("legL", Vector3(0.0, 0, -0.14 + s * 0.05), w)
	_bend("legR", Vector3(-0.03, 0, 0.14 + s * 0.05), w)
	_bend("kneeL", Vector3(-0.08, 0, 0), w)
	_bend("kneeR", Vector3(-0.15, 0, 0), w)
	_bend("spine", Vector3(0.1, 0, 0), w)
	_bend("chest", chest, w)
	_bend("head", head, w)
	_bend("jaw", Vector3(jaw, 0, 0), w)
	_bend("armL", arm_l, w)
	_bend("armR", arm_r, w)
	_bend("elbowL", Vector3(elbow_l, 0, 0), w)
	_bend("elbowR", Vector3(elbow_r, 0, 0), w)


func _animate(delta: float, speed: float) -> void:
	if crawling:
		_animate_crawl(delta, speed)
		return
	visual.position.y = ground_h
	var moving := speed > 0.1
	var running := speed > 2.4
	if moving:
		anim_t += delta * speed / stride * TAU
	else:
		anim_t += delta * 1.6
	twitch_t -= delta
	if twitch_t <= 0.0:
		twitch_t = randf_range(0.8, 3.5)
		twitch = randf_range(-1.0, 1.0)
	twitch = lerpf(twitch, 0.0, minf(1.0, 3.0 * delta))

	var w := minf(1.0, 14.0 * delta)
	var s := sin(anim_t)
	var c := cos(anim_t)
	var lean := 0.12
	if kind == "runner":
		lean = 0.42
	elif is_giant():
		lean = 0.45
	elif kind == "bloater":
		lean = -0.04
	var hip: float = dims["hip"]

	var hips_y := hip - 0.012
	var hips_rot := Vector3.ZERO
	var leg_l := Vector3(0.02, 0, -0.03)
	var leg_r := Vector3(-0.02, 0, 0.03)
	var knee_l := -0.08
	var knee_r := -0.08
	var spine := Vector3(-lean * 0.45, 0, 0)
	var chest := Vector3(-lean * 0.55, 0, 0)
	var head := Vector3(lean * 0.6, twitch * 0.35, head_tilt + sin(anim_t * 0.31) * 0.08)
	var arm_l := Vector3(0.12, 0, -0.07)
	var arm_r := Vector3(0.08, 0, 0.07)
	var elbow_l := 0.22
	var elbow_r := 0.18
	var jaw := -0.1 - maxf(0.0, sin(anim_t * 0.45)) * 0.14

	if moving:
		var amp := 0.72 if running else 0.42
		var bend := 1.5 if running else 0.75
		leg_l.x = s * amp
		leg_r.x = -s * amp * limp
		knee_l = -(0.12 + maxf(0.0, c) * bend)
		knee_r = -(0.12 + maxf(0.0, -c) * bend * limp * limp)
		hips_y = hip - 0.04 + absf(c) * (0.075 if running else 0.04)
		hips_rot = Vector3(0, s * 0.13, c * 0.045 + (1.0 - limp) * maxf(0.0, -s) * 0.14)
		chest.y = -s * 0.2
		spine.z = s * (0.11 if kind == "bloater" else 0.04)
		head.x += absf(s) * 0.08
		if running:
			spine.x -= 0.14
			head.x += 0.14
			if kind == "runner" or kind == "normal":
				arm_l = Vector3(-s * 1.0 + 0.55, 0, -0.18)
				arm_r = Vector3(s * 1.0 + 0.55, 0, 0.18)
				elbow_l = 1.25 + s * 0.35
				elbow_r = 1.25 - s * 0.35
			else:
				arm_l = Vector3(1.15 + s * 0.3, 0, -0.16)
				arm_r = Vector3(1.0 - s * 0.3, 0, 0.16)
				elbow_l = 0.4
				elbow_r = 0.55
			jaw = -0.45 - absf(s) * 0.12
		else:
			arm_l = Vector3(reach + s * 0.16, 0, -0.1)
			arm_r = Vector3(reach * limp * 0.7 - s * 0.2, 0, 0.12)
			elbow_l = 0.3 + c * 0.12
			elbow_r = 0.45 - c * 0.12
	else:
		var breath := sin(anim_t)
		chest.x += breath * 0.035
		spine.z = sin(anim_t * 0.43) * 0.06
		hips_rot.y = sin(anim_t * 0.27) * 0.1
		arm_l.x += breath * 0.06
		arm_r.x -= breath * 0.05

	if kind == "bloater" or is_giant():
		arm_l.z -= 0.22
		arm_r.z += 0.22

	if attack_t >= 0.0:
		var wind := smoothstep(0.0, 0.4, attack_t)
		var hit := smoothstep(0.42, 0.56, attack_t)
		var back := 1.0 - smoothstep(0.7, 1.0, attack_t)
		var up := wind * (1.0 - hit)
		var down := hit * back
		if is_giant():
			# мутант бьёт огромной левой рукой сверху
			arm_l = Vector3(up * 3.0 + down * 0.55, 0, -0.45 * up)
			elbow_l = up * 0.9 + down * 0.15
			arm_r = Vector3(0.6 - down * 0.8, 0, 0.5)
			chest.y = up * 0.55 - down * 0.6
		else:
			arm_l = Vector3(up * 2.55 + down * 0.85 + (1.0 - wind) * reach, 0, -0.35 * up + 0.12 * down)
			arm_r = Vector3(up * 2.4 + down * 0.7 + (1.0 - wind) * reach, 0, 0.35 * up - 0.12 * down)
			elbow_l = up * 1.0 + down * 0.25
			elbow_r = up * 1.1 + down * 0.4
		spine.x += up * 0.22 - down * 0.4
		chest.x += up * 0.12 - down * 0.22
		head.x += -up * 0.1 + down * 0.45
		jaw = -0.15 - (up * 0.55 + down * 0.3)
		leg_l.x += down * 0.45
		knee_l -= down * 0.3
		leg_r.x -= down * 0.2
		w = minf(1.0, 22.0 * delta)

	if flinch > 0.0:
		var f := flinch * flinch
		chest.x += f * 0.42
		chest.y += f * 0.3 * flinch_dir
		head.x += f * 0.5
		head.z += f * 0.25 * flinch_dir
		arm_l.z -= f * 0.4
		arm_r.z += f * 0.4
		w = minf(1.0, 24.0 * delta)

	var hips: Node3D = pivots["hips"]
	hips.position.y = lerpf(hips.position.y, hips_y, w)
	_bend("hips", hips_rot, w)
	_bend("legL", leg_l, w)
	_bend("legR", leg_r, w)
	_bend("kneeL", Vector3(knee_l, 0, 0), w)
	_bend("kneeR", Vector3(knee_r, 0, 0), w)
	_bend("spine", spine, w)
	_bend("chest", chest, w)
	_bend("head", head, w)
	_bend("jaw", Vector3(jaw, 0, 0), w)
	_bend("armL", arm_l, w)
	_bend("armR", arm_r, w)
	_bend("elbowL", Vector3(elbow_l, 0, 0), w)
	_bend("elbowR", Vector3(elbow_r, 0, 0), w)
