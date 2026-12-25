extends Control
## Мобильное управление с поддержкой нескольких одновременных касаний.
## Кнопки — круги и пилюли с золотой рамкой. Кнопку можно скрыть: ОКНО показывается только рядом с окном.

signal look(delta_px: Vector2)
signal move_changed(v: Vector2)
signal jump_pressed
signal crouch_toggled(on: bool)
signal reload_pressed
signal flashlight_toggled(on: bool)
signal sprint_changed(on: bool)
signal pause_pressed
signal weapon_pressed
signal grenade_pressed
signal trap_pressed
signal repair_pressed

const JOY_RADIUS := 100.0
const LABELS := {
	"shoot": "ОГОНЬ",
	"aim": "ПРИЦЕЛ",
	"reload": "ПЕРЕЗАР.",
	"jump": "ПРЫЖОК",
	"crouch": "ПРИСЕСТЬ",
	"flash": "ФОНАРИК",
	"sprint": "БЕГ",
	"pause": "ПАУЗА",
	"weapon": "ОРУЖИЕ",
	"grenade": "ГРАНАТА",
	"trap": "РАСТЯЖКА",
	"repair": "ОКНО",
}
const TEXT_COLOR := Color(1.0, 0.96, 0.88, 0.95)
const GOLD := Color(0.92, 0.76, 0.42)

var joy_index := -1
var joy_center := Vector2.ZERO
var joy_pos := Vector2.ZERO
var look_index := -1
var shoot_index := -1
var sprint_index := -1
var crouch_on := false
var aim_on := false
var flashlight_on := false
var shoot_held := false
var sprint_held := false
var joy_default := Vector2.ZERO
var buttons := {}        # key -> Rect2: область нажатия и рисования
var hidden_keys := {}    # скрытые кнопки
var _styles := {}        # кэш стилей кнопок


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_viewport().size_changed.connect(_layout)
	_layout()


func _layout() -> void:
	var s := get_viewport_rect().size
	joy_default = Vector2(minf(180.0, s.x * 0.24), s.y - minf(160.0, s.y * 0.24))
	# правый большой палец: ОГОНЬ крупно в центре, остальное — вокруг него
	buttons = {
		"shoot": _circle(s.x - 112.0, s.y - 118.0, 66.0),
		"jump": _circle(s.x - 112.0, s.y - 258.0, 46.0),
		"aim": _circle(s.x - 226.0, s.y - 118.0, 44.0),
		"sprint": _circle(s.x - 226.0, s.y - 222.0, 42.0),
		"crouch": _circle(s.x - 330.0, s.y - 118.0, 44.0),
		"reload": _circle(s.x - 330.0, s.y - 222.0, 44.0),
		"weapon": _circle(s.x - 112.0, s.y - 352.0, 36.0),
		"grenade": _circle(s.x - 212.0, s.y - 352.0, 36.0),
		"trap": _circle(s.x - 312.0, s.y - 352.0, 36.0),
		"repair": _circle(s.x - 412.0, s.y - 352.0, 36.0),
		"flash": _pill(s.x - 250.0, 22.0, 120.0, 44.0),
		"pause": _pill(s.x - 122.0, 22.0, 104.0, 44.0),
	}
	_styles.clear()
	queue_redraw()


func _circle(cx: float, cy: float, r: float) -> Rect2:
	return Rect2(cx - r, cy - r, r * 2.0, r * 2.0)


func _pill(x: float, y: float, w: float, h: float) -> Rect2:
	return Rect2(x, y, w, h)


func _button_at(p: Vector2) -> String:
	for key in buttons:
		if hidden_keys.has(key):
			continue
		if buttons[key].has_point(p):
			return key
	return ""


## Показать или скрыть кнопку. Скрытая кнопка не рисуется и не реагирует на касания.
func set_action_visible(key: String, on: bool) -> void:
	var now_visible := not hidden_keys.has(key)
	if now_visible == on:
		return
	if on:
		hidden_keys.erase(key)
	else:
		hidden_keys[key] = true
	queue_redraw()


func _press(btn: String, idx: int) -> void:
	match btn:
		"shoot":
			shoot_index = idx
			shoot_held = true
		"sprint":
			sprint_index = idx
			sprint_held = true
			sprint_changed.emit(true)
		"jump":
			jump_pressed.emit()
		"crouch":
			crouch_on = not crouch_on
			crouch_toggled.emit(crouch_on)
		"aim":
			aim_on = not aim_on
		"reload":
			reload_pressed.emit()
		"flash":
			flashlight_on = not flashlight_on
			flashlight_toggled.emit(flashlight_on)
		"pause":
			pause_pressed.emit()
		"weapon":
			weapon_pressed.emit()
		"grenade":
			grenade_pressed.emit()
		"trap":
			trap_pressed.emit()
		"repair":
			repair_pressed.emit()


func _input(event: InputEvent) -> void:
	var s := get_viewport_rect().size
	var t := event as InputEventScreenTouch
	var d := event as InputEventScreenDrag
	if t != null:
		var p: Vector2 = t.position
		if t.pressed:
			var hit := _button_at(p)
			if hit != "":
				_press(hit, t.index)
			elif p.x < s.x * 0.43 and joy_index == -1:
				joy_index = t.index
				joy_center = p
				joy_pos = p
			elif p.x >= s.x * 0.43 and look_index == -1:
				look_index = t.index
		else:
			if t.index == joy_index:
				joy_index = -1
				move_changed.emit(Vector2.ZERO)
			elif t.index == look_index:
				look_index = -1
			elif t.index == shoot_index:
				shoot_index = -1
				shoot_held = false
			elif t.index == sprint_index:
				sprint_index = -1
				sprint_held = false
				sprint_changed.emit(false)
		queue_redraw()
	elif d != null:
		if d.index == joy_index:
			var off: Vector2 = d.position - joy_center
			if off.length() > JOY_RADIUS:
				off = off.normalized() * JOY_RADIUS
			joy_pos = joy_center + off
			var v := off / JOY_RADIUS
			move_changed.emit(Vector2(v.x, -v.y))
			queue_redraw()
		elif d.index == look_index:
			look.emit(d.relative)


func set_crouch_state(value: bool) -> void:
	crouch_on = value
	queue_redraw()


func reset_controls() -> void:
	joy_index = -1
	look_index = -1
	shoot_index = -1
	sprint_index = -1
	shoot_held = false
	sprint_held = false
	aim_on = false
	move_changed.emit(Vector2.ZERO)
	sprint_changed.emit(false)
	queue_redraw()


func _is_active(key: String) -> bool:
	match key:
		"shoot":
			return shoot_held
		"sprint":
			return sprint_held
		"crouch":
			return crouch_on
		"aim":
			return aim_on
		"flash":
			return flashlight_on
	return false


## Стиль кнопки: радиус равен половине меньшей стороны, поэтому квадрат становится кругом, а прямоугольник — пилюлей.
func _style(key: String, active: bool) -> StyleBoxFlat:
	var id := key + ("|on" if active else "|off")
	if _styles.has(id):
		return _styles[id]
	var r: Rect2 = buttons[key]
	var radius := int(minf(r.size.x, r.size.y) * 0.5)
	var fill := Color(0.07, 0.07, 0.08, 0.55)
	var border := Color(GOLD.r, GOLD.g, GOLD.b, 0.6)
	if key == "shoot":
		fill = Color(0.42, 0.07, 0.05, 0.62)
		border = Color(0.95, 0.42, 0.3, 0.85)
	elif key == "pause" or key == "flash":
		fill = Color(0.07, 0.07, 0.09, 0.62)
	if active:
		fill = Color(0.85, 0.5, 0.2, 0.8)
		border = Color(1.0, 0.86, 0.5, 1.0)
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.border_width_left = 3
	sb.border_width_right = 3
	sb.border_width_top = 3
	sb.border_width_bottom = 3
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	_styles[id] = sb
	return sb


func _draw() -> void:
	# джойстик: полупрозрачное кольцо и ручка
	var base := joy_center if joy_index != -1 else joy_default
	var knob := joy_pos if joy_index != -1 else joy_default
	draw_circle(base, JOY_RADIUS, Color(0.05, 0.05, 0.06, 0.35))
	draw_arc(base, JOY_RADIUS, 0, TAU, 48, Color(GOLD.r, GOLD.g, GOLD.b, 0.45), 3.0)
	draw_circle(knob, 40, Color(GOLD.r, GOLD.g, GOLD.b, 0.35))
	draw_arc(knob, 40, 0, TAU, 32, Color(1.0, 0.9, 0.6, 0.6), 2.0)

	var f := ThemeDB.fallback_font
	for key in buttons:
		if hidden_keys.has(key):
			continue
		var r: Rect2 = buttons[key]
		draw_style_box(_style(key, _is_active(key)), r)
		var label: String = LABELS[key]
		var font_size := 16 if r.size.x >= 90.0 else 14
		var tw: float = f.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		draw_string(f, Vector2(r.position.x + (r.size.x - tw) * 0.5, r.get_center().y + font_size * 0.36), label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, TEXT_COLOR)
