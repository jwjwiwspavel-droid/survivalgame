extends CanvasLayer
## Всё сюжетное на экране: переговоры по рации, заголовки глав, стрелка к цели,
## полоска босса, вступление, концовка и дневник Кати.

signal intro_finished
signal continue_pressed
signal restart_pressed

const Text := preload("res://scripts/story_text.gd")

const COLORS := {
	"ВЕРА": Color(0.45, 0.9, 0.85), "ТЫ": Color(0.95, 0.95, 0.95), "КАТЯ": Color(1.0, 0.62, 0.75),
	"СЕВЕРИН": Color(1.0, 0.3, 0.22), "ПИЛОТ": Color(1.0, 0.85, 0.35), "ЖУРНАЛ": Color(0.78, 0.8, 0.55),
	"РАЦИЯ": Color(0.65, 0.7, 0.75),
}
const GOLD := Color(0.92, 0.76, 0.42)

var story
var day_night

var _root: Control            # всё, что видно во время игры
var _radio: PanelContainer
var _who: Label
var _line: Label
var _queue: Array = []
var _typed := 0.0
var _hold := 0.0
var _title_box: VBoxContainer
var _title_small: Label
var _title_big: Label
var _title_t := 0.0
var _marker: Control
var _beacon: MeshInstance3D
var _beacon_mat: ShaderMaterial
var _beep: AudioStreamPlayer

var _scene: Control           # вступление и концовка
var _scene_text: Label
var _scene_buttons: HBoxContainer
var _pages: Array = []
var _page_i := 0
var _page_t := 0.0
var _cam: Camera3D
var _cam_t := 0.0
var _mode := ""               # "intro", "ending" или ""
var _saved_time := 8.0

var _journal: CanvasLayer
var _journal_box: VBoxContainer


func _ready() -> void:
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_marker = Control.new()
	_marker.set_anchors_preset(Control.PRESET_FULL_RECT)
	_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marker.draw.connect(_draw_marker)
	_root.add_child(_marker)
	_build_radio()
	_build_title()
	_build_scene()
	_build_journal()
	_build_beacon()
	_beep = AudioStreamPlayer.new()
	_beep.stream = _radio_beep()
	_beep.volume_db = -8.0
	add_child(_beep)


## Идёт вступление или концовка.
func in_scene() -> bool:
	return _mode != ""


func set_shown(on: bool) -> void:
	_root.visible = on
	if _beacon != null:
		_beacon.visible = on


# ---------- рация ----------

func _build_radio() -> void:
	_radio = PanelContainer.new()
	_radio.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_radio.offset_left = -300.0
	_radio.offset_right = 300.0
	_radio.offset_top = 136.0
	_radio.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_radio.add_theme_stylebox_override("panel", _box(Color(0.03, 0.05, 0.06, 0.8), Color(0.3, 0.5, 0.5, 0.7)))
	_radio.visible = false
	_root.add_child(_radio)
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_radio.add_child(col)
	_who = _label("", 17, GOLD)
	col.add_child(_who)
	_line = _label("", 20, Color(0.93, 0.93, 0.9))
	_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_line.custom_minimum_size = Vector2(570, 0)
	col.add_child(_line)


func say(speaker: String, text: String) -> void:
	_queue.append([speaker, text])


func clear_radio() -> void:
	_queue.clear()
	_radio.visible = false
	_hold = 0.0


func _radio_process(delta: float) -> void:
	if _radio.visible:
		var total := _line.text.length()
		if _line.visible_characters < total:
			_typed += delta * 48.0
			_line.visible_characters = mini(int(_typed), total)
		else:
			# накопились реплики — читаем быстрее, чтобы рация не отставала от событий
			_hold -= delta * (1.0 + 0.35 * _queue.size())
			if _hold <= 0.0:
				_radio.visible = false
		return
	if _queue.is_empty():
		return
	var l: Array = _queue.pop_front()
	_who.text = l[0]
	_who.add_theme_color_override("font_color", COLORS.get(l[0], GOLD))
	_line.text = l[1]
	_line.visible_characters = 0
	_typed = 0.0
	_hold = 1.6 + float(l[1].length()) * 0.028
	_radio.reset_size()
	_radio.visible = true
	_beep.play()


# ---------- заголовок главы ----------

func _build_title() -> void:
	_title_box = VBoxContainer.new()
	_title_box.set_anchors_preset(Control.PRESET_CENTER)
	_title_box.offset_left = -400.0
	_title_box.offset_right = 400.0
	_title_box.offset_top = -110.0
	_title_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_box.modulate.a = 0.0
	_root.add_child(_title_box)
	_title_small = _label("", 24, GOLD)
	_title_small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_box.add_child(_title_small)
	_title_big = _label("", 52, Color(0.96, 0.93, 0.86))
	_title_big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_box.add_child(_title_big)


func show_chapter(number: int, title: String) -> void:
	_title_small.text = "ГЛАВА %d" % number
	_title_big.text = title.to_upper()
	_title_t = 4.0


# ---------- стрелка к цели, столб света и полоска босса ----------

func _build_beacon() -> void:
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, fog_disabled, cull_disabled;
uniform float near_fade = 1.0;
varying float h;
void vertex() {
	h = VERTEX.y / 30.0 + 0.5;
}
void fragment() {
	float edge = pow(abs(dot(NORMAL, VIEW)), 1.5);
	ALBEDO = vec3(1.0, 0.72, 0.28) * (1.0 - h) * (1.0 - h) * edge * 0.55 * near_fade;
}
"""
	_beacon_mat = ShaderMaterial.new()
	_beacon_mat.shader = shader
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.35
	cyl.bottom_radius = 0.35
	cyl.height = 30.0
	cyl.radial_segments = 10
	cyl.rings = 1
	cyl.cap_top = false
	cyl.cap_bottom = false
	_beacon = MeshInstance3D.new()
	_beacon.mesh = cyl
	_beacon.material_override = _beacon_mat
	_beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_beacon.visible = false
	add_child(_beacon)


func _target():
	if story == null or _mode != "" or not story.active:
		return null
	return story.target()


func _update_beacon() -> void:
	var at = _target()
	if at == null or not _root.visible:
		_beacon.visible = false
		return
	_beacon.visible = true
	_beacon.global_position = Vector3(at.x, 15.0, at.z)
	var cam := get_viewport().get_camera_3d()
	if cam != null:
		# вблизи столб гаснет, чтобы не закрывать обзор
		var d := Vector2(cam.global_position.x - at.x, cam.global_position.z - at.z).length()
		_beacon_mat.set_shader_parameter("near_fade", smoothstep(3.0, 14.0, d))


func _draw_marker() -> void:
	var s := _marker.size
	var font := ThemeDB.fallback_font
	if story != null and _mode == "":
		var frac: float = story.boss_health()
		if frac >= 0.0:
			var w := 420.0
			var top := Vector2(s.x * 0.5 - w * 0.5, s.y - 38.0)
			_marker.draw_rect(Rect2(top - Vector2(3, 3), Vector2(w + 6, 18)), Color(0, 0, 0, 0.7))
			_marker.draw_rect(Rect2(top, Vector2(w * frac, 12)), Color(0.82, 0.12, 0.1))
			_marker.draw_string_outline(font, top + Vector2(0, -8), "ГЛАВВРАЧ СЕВЕРИН", HORIZONTAL_ALIGNMENT_CENTER, w, 18, 6, Color.BLACK)
			_marker.draw_string(font, top + Vector2(0, -8), "ГЛАВВРАЧ СЕВЕРИН", HORIZONTAL_ALIGNMENT_CENTER, w, 18, Color(1, 0.75, 0.7))
	var at = _target()
	var cam := get_viewport().get_camera_3d()
	if at == null or cam == null:
		return
	var world: Vector3 = at + Vector3(0, 1.6, 0)
	var dist := Vector2(cam.global_position.x - at.x, cam.global_position.z - at.z).length()
	if dist < 3.0:
		return
	var local := cam.global_transform.affine_inverse() * world
	var box := Rect2(360.0, 130.0, s.x - 720.0, s.y - 260.0)
	var screen := Vector2.ZERO
	var inside := false
	if local.z < 0.0:
		screen = cam.unproject_position(world)
		inside = box.has_point(screen)
	var col := Color(1.0, 0.78, 0.3)
	if inside:
		var d := 9.0
		_marker.draw_colored_polygon(PackedVector2Array([screen + Vector2(0, -d), screen + Vector2(d, 0), screen + Vector2(0, d), screen + Vector2(-d, 0)]), Color(col, 0.9))
	else:
		# цель за краем экрана: стрелка с той стороны, куда поворачивать
		var dir := Vector2(local.x, -local.y if local.z < 0.0 else maxf(-local.y, absf(local.x) * 0.3 + 1.0))
		if dir.length() < 0.001:
			dir = Vector2.DOWN
		dir = dir.normalized()
		var half := box.size * 0.5
		var k := minf(half.x / maxf(absf(dir.x), 0.001), half.y / maxf(absf(dir.y), 0.001))
		screen = box.get_center() + dir * k
		var side := Vector2(-dir.y, dir.x)
		_marker.draw_colored_polygon(PackedVector2Array([screen + dir * 14.0, screen - dir * 8.0 + side * 11.0, screen - dir * 8.0 - side * 11.0]), Color(col, 0.95))
	var text := "%d м" % int(dist)
	_marker.draw_string_outline(font, screen + Vector2(-40, 30), text, HORIZONTAL_ALIGNMENT_CENTER, 80, 16, 6, Color.BLACK)
	_marker.draw_string(font, screen + Vector2(-40, 30), text, HORIZONTAL_ALIGNMENT_CENTER, 80, 16, col)


# ---------- вступление и концовка ----------

func _build_scene() -> void:
	_scene = Control.new()
	_scene.set_anchors_preset(Control.PRESET_FULL_RECT)
	_scene.visible = false
	add_child(_scene)
	# кинополосы сверху и снизу
	for bottom in [false, true]:
		var bar := ColorRect.new()
		bar.color = Color(0, 0, 0, 0.86 if bottom else 1.0)
		bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE if bottom else Control.PRESET_TOP_WIDE)
		if bottom:
			bar.offset_top = -280.0
		else:
			bar.offset_bottom = 70.0
		_scene.add_child(bar)
	_scene_text = _label("", 26, Color(0.95, 0.93, 0.87))
	_scene_text.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_scene_text.offset_top = -268.0
	_scene_text.offset_bottom = -92.0
	_scene_text.offset_left = 150.0
	_scene_text.offset_right = -150.0
	_scene_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_scene_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_scene_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_scene.add_child(_scene_text)
	_scene_buttons = HBoxContainer.new()
	_scene_buttons.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_scene_buttons.offset_top = -84.0
	_scene_buttons.offset_bottom = -18.0
	_scene_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_scene_buttons.add_theme_constant_override("separation", 24)
	_scene.add_child(_scene_buttons)
	_cam = Camera3D.new()
	_cam.far = 320.0
	_cam.fov = 62.0
	add_child(_cam)


func _scene_button(text: String, action: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(280, 62)
	b.add_theme_font_size_override("font_size", 22)
	b.pressed.connect(action)
	_scene_buttons.add_child(b)


func _clear_buttons() -> void:
	for c in _scene_buttons.get_children():
		_scene_buttons.remove_child(c)
		c.queue_free()


func _show_page() -> void:
	_scene_text.text = _pages[_page_i]
	_scene_text.visible_characters = 0
	_page_t = 0.0


## Вступление: камера летит над вечерним городом, игра на паузе.
func play_intro() -> void:
	clear_radio()
	_title_t = 0.0
	_mode = "intro"
	set_shown(false)
	get_tree().paused = true
	_saved_time = day_night.time_of_day
	day_night.process_mode = Node.PROCESS_MODE_ALWAYS
	day_night.external_time = true
	day_night.time_of_day = 19.1
	_pages = Text.INTRO.duplicate()
	_page_i = 0
	_cam_t = 0.0
	_scene.visible = true
	_cam.current = true
	Input.emulate_mouse_from_touch = true
	_clear_buttons()
	_scene_button("ДАЛЕЕ", _intro_next)
	_scene_button("ПРОПУСТИТЬ", _intro_end)
	_show_page()


func _intro_next() -> void:
	# первое нажатие дописывает текст, второе листает
	if _scene_text.visible_characters < _scene_text.text.length():
		_page_t = 100.0
		return
	_page_i += 1
	if _page_i >= _pages.size():
		_intro_end()
	else:
		_show_page()


func _intro_end() -> void:
	if _mode != "intro":
		return
	_mode = ""
	_scene.visible = false
	day_night.time_of_day = _saved_time
	day_night.external_time = false
	day_night.process_mode = Node.PROCESS_MODE_INHERIT
	set_shown(true)
	Input.emulate_mouse_from_touch = false
	intro_finished.emit()


## Концовка: камера уходит вверх вслед за вертолётом, под ней остаётся город.
func play_ending(all_pages: bool, stats: String) -> void:
	_mode = "ending"
	set_shown(false)
	clear_radio()
	_pages = Text.ENDING.duplicate()
	_pages.append(Text.ENDING_GOOD if all_pages else Text.ENDING_OPEN)
	_pages.append(("КОНЕЦ. ТЫ НАШЁЛ КАТЮ." if all_pages else "КОНЕЦ.") + "\n\n" + stats)
	_page_i = 0
	_cam_t = 0.0
	_scene.visible = true
	_cam.current = true
	Input.emulate_mouse_from_touch = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_clear_buttons()
	_scene_button("ДАЛЕЕ", _ending_next)
	_show_page()


func _ending_next() -> void:
	if _scene_text.visible_characters < _scene_text.text.length():
		_page_t = 100.0
		return
	_page_i += 1
	_show_page()
	if _page_i >= _pages.size() - 1:
		_clear_buttons()
		_scene_button("ОСТАТЬСЯ В ГОРОДЕ", func(): _ending_close(); continue_pressed.emit())
		_scene_button("НАЧАТЬ СНАЧАЛА", func(): _ending_close(); restart_pressed.emit())


func _ending_close() -> void:
	_mode = ""
	_scene.visible = false
	set_shown(true)
	Input.emulate_mouse_from_touch = false


func _scene_process(delta: float) -> void:
	_cam_t += delta
	_page_t += delta
	_scene_text.visible_characters = mini(int(_page_t * 40.0), _scene_text.text.length())
	if _mode == "intro":
		var a := 0.7 + _cam_t * 0.045
		_cam.look_at_from_position(Vector3(sin(a) * 58.0, 30.0 - minf(_cam_t * 0.35, 9.0), cos(a) * 58.0), Vector3(0, 4.0, 0), Vector3.UP)
	elif story != null and story.heli != null:
		var h: Vector3 = story.heli.global_position + Vector3(0, 1.8, 0)
		_cam.look_at_from_position(h + Vector3(10.0 + _cam_t * 0.25, 5.0 + _cam_t * 0.45, 13.0 + _cam_t * 0.2), h - Vector3(0, minf(_cam_t * 0.2, 5.0), 0), Vector3.UP)


# ---------- дневник Кати ----------

func _build_journal() -> void:
	_journal = CanvasLayer.new()
	_journal.layer = 12
	_journal.process_mode = Node.PROCESS_MODE_ALWAYS
	_journal.visible = false
	add_child(_journal)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.02, 0.02, 0.94)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_journal.add_child(shade)
	var column := VBoxContainer.new()
	column.set_anchors_preset(Control.PRESET_FULL_RECT)
	column.offset_left = 180.0
	column.offset_right = -180.0
	column.offset_top = 30.0
	column.offset_bottom = -30.0
	column.add_theme_constant_override("separation", 14)
	_journal.add_child(column)
	var head := _label("ДНЕВНИК КАТИ", 34, GOLD)
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(head)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	_journal_box = VBoxContainer.new()
	_journal_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_journal_box.add_theme_constant_override("separation", 16)
	scroll.add_child(_journal_box)
	var close := Button.new()
	close.text = "ЗАКРЫТЬ"
	close.custom_minimum_size = Vector2(300, 64)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.add_theme_font_size_override("font_size", 24)
	close.pressed.connect(func(): _journal.visible = false)
	column.add_child(close)


func open_journal(found: int) -> void:
	for c in _journal_box.get_children():
		_journal_box.remove_child(c)
		c.queue_free()
	for i in Text.DIARY.size():
		var text: String = "%d. %s" % [i + 1, Text.DIARY[i] if i < found else "— страница не найдена —"]
		var l := _label(text, 21, Color(0.93, 0.9, 0.82) if i < found else Color(0.45, 0.45, 0.42))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_journal_box.add_child(l)
	_journal.visible = true


func close_journal() -> void:
	_journal.visible = false


# ---------- общее ----------

func _process(delta: float) -> void:
	if _mode != "":
		_scene_process(delta)
	_update_beacon()
	if get_tree().paused:
		return
	_radio_process(delta)
	_title_t -= delta
	_title_box.modulate.a = clampf(minf(_title_t, (4.0 - _title_t) * 2.0), 0.0, 1.0)
	_marker.queue_redraw()


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color.BLACK)
	l.add_theme_constant_override("outline_size", 6)
	return l


func _box(fill: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 8
	sb.content_margin_bottom = 10
	return sb


func _radio_beep() -> AudioStreamWAV:
	var rate := 22050
	var count := int(rate * 0.28)
	var data := PackedByteArray()
	data.resize(count * 2)
	for i in count:
		var t := float(i) / rate
		var s := 0.0
		if t < 0.07:
			s = randf_range(-0.5, 0.5)
		elif t < 0.14:
			s = sin(TAU * 1250.0 * t) * 0.35
		elif t > 0.17 and t < 0.25:
			s = sin(TAU * 950.0 * t) * 0.3
		data.encode_s16(i * 2, int(s * 22000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = rate
	wav.data = data
	return wav
