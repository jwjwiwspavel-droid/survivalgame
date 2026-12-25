extends CharacterBody3D
## Игрок от первого лица. Поддерживает сенсорное управление и клавиатуру.

signal crouch_state_changed(is_crouching: bool)

const WALK_SPEED := 4.0
const SPRINT_SPEED := 6.2
const CROUCH_SPEED := 1.9
const JUMP_VELOCITY := 4.5
var look_sens := 0.004
const STAND_HEIGHT := 1.8
const CROUCH_HEIGHT := 1.1

var move_input := Vector2.ZERO
var sprint_held := false
var crouching := false
var camera: Camera3D
var head: Node3D
var col: CollisionShape3D
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
var survival
var weapon
var speed_mult := 1.0
var concealed := false           # игрок в укреплённом доме ночью: зомби его не видят
var leg_wound := false       # рана на ноге после тяжёлого удара: медленнее и без бега, пока не перевязан
const HEAVY_HIT := 17.0      # удар сильнее этого ранит ногу
var tracks: Array = []       # следы: точки на земле, по которым игрок шёл (старые в начале)
const TRACK_STEP := 1.5      # новая точка следа — каждые 1.5 м пути
const TRACK_MAX := 80        # в памяти хранится не больше 80 точек


func _ready() -> void:
	add_to_group("player")
	collision_layer = 1
	# Зомби находятся на слое 2. Игрок должен физически сталкиваться с ними.
	collision_mask = 1 | 2
	floor_snap_length = 0.25
	floor_max_angle = deg_to_rad(50.0)

	col = CollisionShape3D.new()
	var shape := CapsuleShape3D.new()
	shape.radius = 0.35
	shape.height = STAND_HEIGHT
	col.shape = shape
	col.position.y = STAND_HEIGHT * 0.5
	add_child(col)

	head = Node3D.new()
	head.position.y = 1.6
	add_child(head)
	camera = Camera3D.new()
	camera.fov = 75.0
	camera.near = 0.08
	camera.far = 220.0
	head.add_child(camera)
	camera.current = true


func rotate_look(delta_px: Vector2) -> void:
	rotate_y(-delta_px.x * look_sens)
	head.rotation.x = clampf(head.rotation.x - delta_px.y * look_sens, -1.45, 1.45)


func take_damage(amount: float) -> void:
	if survival:
		survival.damage(amount)
	if amount >= HEAVY_HIT:
		leg_wound = true


func apply_item(kind: String) -> void:
	match kind:
		"food":
			survival.eat(35.0)
		"water":
			survival.drink(40.0)
		"medkit":
			survival.heal(40.0)
		"bandage":
			leg_wound = false
		"ammo":
			weapon.add_ammo(12)
		"crate":
			survival.eat(20.0)
			survival.drink(25.0)
			weapon.add_ammo(8)


func jump() -> void:
	if is_on_floor() and not crouching:
		velocity.y = JUMP_VELOCITY


func set_crouch(value: bool) -> void:
	if value == crouching:
		return
	if not value and not _can_stand_up():
		crouch_state_changed.emit(true)
		return
	crouching = value
	var shape := col.shape as CapsuleShape3D
	shape.height = CROUCH_HEIGHT if value else STAND_HEIGHT
	col.position.y = shape.height * 0.5
	crouch_state_changed.emit(crouching)


func _can_stand_up() -> bool:
	if get_world_3d() == null:
		return true
	var standing := CapsuleShape3D.new()
	standing.radius = 0.35
	standing.height = STAND_HEIGHT
	var query := PhysicsShapeQueryParameters3D.new()
	query.shape = standing
	query.transform = global_transform * Transform3D(Basis.IDENTITY, Vector3(0.0, STAND_HEIGHT * 0.5 + 0.03, 0.0))
	query.collision_mask = collision_mask
	query.exclude = [get_rid()]
	query.margin = 0.0
	return get_world_3d().direct_space_state.intersect_shape(query, 8).is_empty()


func _get_move_vector() -> Vector2:
	var keyboard := Vector2.ZERO
	keyboard.x = (1.0 if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT) else 0.0) - (1.0 if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT) else 0.0)
	keyboard.y = (1.0 if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP) else 0.0) - (1.0 if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN) else 0.0)
	if keyboard.length_squared() > 0.0:
		return keyboard.normalized()
	return move_input.limit_length(1.0)


func _physics_process(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		if velocity.y < 0.0:
			velocity.y = 0.0

	var target_head := 1.0 if crouching else 1.6
	head.position.y = lerpf(head.position.y, target_head, 10.0 * delta)

	var input_dir := _get_move_vector()
	var local_dir := Vector3(input_dir.x, 0.0, -input_dir.y)
	var world_dir := (global_transform.basis * local_dir).normalized()
	var wants_sprint := (sprint_held or Input.is_key_pressed(KEY_SHIFT)) and not crouching and not leg_wound and input_dir.length_squared() > 0.05
	var speed := CROUCH_SPEED if crouching else WALK_SPEED
	if wants_sprint and survival != null:
		if survival.consume_stamina(22.0 * delta):
			speed = SPRINT_SPEED
	else:
		if survival != null:
			survival.restore_stamina(15.0 * delta)

	if leg_wound:
		speed *= 0.55   # хромаешь
	velocity.x = world_dir.x * speed * speed_mult
	velocity.z = world_dir.z * speed * speed_mult
	move_and_slide()
	_leave_track()


## Оставляет след на земле: зомби могут пойти по нему, даже когда игрока не видно.
func _leave_track() -> void:
	if not is_on_floor() or Vector2(velocity.x, velocity.z).length() < 0.5:
		return
	var spot := Vector3(global_position.x, 0.0, global_position.z)
	if not tracks.is_empty():
		var last: Vector3 = tracks[tracks.size() - 1]
		if Vector2(spot.x - last.x, spot.z - last.z).length() < TRACK_STEP:
			return
	tracks.append(spot)
	if tracks.size() > TRACK_MAX:
		tracks.pop_front()


func _unhandled_input(event: InputEvent) -> void:
	# Удобное управление мышью в редакторе/на ПК: удерживай ПКМ для обзора.
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if event.pressed else Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		rotate_look(event.relative)
