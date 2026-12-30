extends CanvasLayer
## Главное меню при запуске и на паузе. Разделы: «Играть», «По сети» (игра на двоих по Wi-Fi),
## «Рекорды», «Настройки». Работает, пока игра на паузе.

signal play_requested
signal continue_requested
signal settings_changed
signal net_host_requested
signal net_join_requested(ip: String)

const SettingsScript := preload("res://scripts/settings.gd")

const GOLD := Color(0.92, 0.76, 0.42)
const GOLD_DIM := Color(0.55, 0.45, 0.26)
const CARD := Color(0.05, 0.06, 0.055, 0.94)
const FILL := Color(0.13, 0.14, 0.12, 0.96)
const FILL_HOVER := Color(0.2, 0.19, 0.14, 0.98)
const FILL_PRIMARY := Color(0.62, 0.42, 0.14, 1.0)
const FILL_PRIMARY_HOVER := Color(0.75, 0.52, 0.18, 1.0)
const TEXT := Color(0.94, 0.92, 0.86)
const TEXT_DIM := Color(0.6, 0.62, 0.58)
const BLOOD := Color(0.55, 0.12, 0.1)

var card: PanelContainer
var main_panel: Control
var records_panel: Control
var settings_panel: Control
var quality_buttons: Array = []
var difficulty_buttons: Array = []
var fps_button: Button
var sens_label: Label
var vol_label: Label
var rec_labels: Dictionary = {}
var unlock_box: VBoxContainer
var net_panel: Control
var play_button: Button
var continue_button: Button
var net_status: Label
var ip_edit: LineEdit


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	# затемнение и красноватый отблеск у горизонта
	var bg := ColorRect.new()
	bg.color = Color(0.015, 0.02, 0.025, 0.72)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var glow := ColorRect.new()
	glow.color = Color(0.4, 0.08, 0.05, 0.12)
	glow.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	glow.offset_top = -180.0
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(glow)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	card = PanelContainer.new()
	card.add_theme_stylebox_override("panel", _box(CARD, GOLD_DIM, 2, 18, 34, 26))
	center.add_child(card)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	column.custom_minimum_size = Vector2(520, 0)
	card.add_child(column)
	column.add_child(_header())

	main_panel = _build_main()
	net_panel = _build_net()
	records_panel = _build_records()
	settings_panel = _build_settings()
	column.add_child(main_panel)
	column.add_child(net_panel)
	column.add_child(records_panel)
	column.add_child(settings_panel)
	_show_panel(main_panel)
	Input.emulate_mouse_from_touch = true  # кнопки нажимаются пальцем


## Заголовок одинаковый на всех экранах: название, строка с подзаголовком и золотая черта.
func _header() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var title := _label("ЗОМБИ: ВЫЖИВАНИЕ", 44, GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var sub := _label("Заречный закрыт на карантин. Где-то там твоя сестра.", 19, TEXT_DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(sub)
	var line := ColorRect.new()
	line.color = GOLD_DIM
	line.custom_minimum_size = Vector2(0, 3)
	box.add_child(line)
	return box


func _build_main() -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	column.add_child(_spacer(4))
	continue_button = _button(column, "ПРОДОЛЖИТЬ", true)
	continue_button.pressed.connect(func(): continue_requested.emit())
	continue_button.visible = false
	play_button = _button(column, "ИГРАТЬ", true)
	play_button.pressed.connect(func(): play_requested.emit())
	var records := _button(column, "РЕКОРДЫ")
	records.pressed.connect(_show_records)
	var net := _button(column, "ПО СЕТИ (ДЛЯ ДВОИХ)")
	net.pressed.connect(_show_net)
	var settings := _button(column, "НАСТРОЙКИ")
	settings.pressed.connect(_show_settings)
	return column


## Игра на двоих по Wi-Fi: один создаёт игру и называет адрес, второй вводит его.
func _build_net() -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	column.add_child(_spacer(4))
	column.add_child(_caption("Оба игрока в одной Wi-Fi сети. Один создаёт игру, второй подключается по её адресу."))
	var create := _button(column, "СОЗДАТЬ ИГРУ", true)
	create.pressed.connect(func(): net_host_requested.emit())
	ip_edit = LineEdit.new()
	ip_edit.placeholder_text = "адрес хоста, например 192.168.0.12"
	ip_edit.custom_minimum_size = Vector2(440, 60)
	ip_edit.add_theme_font_size_override("font_size", 22)
	column.add_child(ip_edit)
	var join := _button(column, "ПОДКЛЮЧИТЬСЯ")
	join.pressed.connect(func(): net_join_requested.emit(ip_edit.text.strip_edges()))
	net_status = _label("Пока не в сети", 20, TEXT_DIM)
	net_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(net_status)
	var back := _button(column, "НАЗАД")
	back.pressed.connect(_show_main)
	return column


## Есть сохранённая глава — сверху появляется «ПРОДОЛЖИТЬ».
func set_save(stage: int) -> void:
	continue_button.visible = stage > 0
	continue_button.text = "ПРОДОЛЖИТЬ: ГЛАВА %d" % (stage + 1)
	play_button.text = "НОВАЯ ИСТОРИЯ" if stage > 0 else "ИГРАТЬ"
	# золотая кнопка на экране одна: главное действие
	play_button.add_theme_stylebox_override("normal", _box(FILL if stage > 0 else FILL_PRIMARY, GOLD_DIM, 2, 12, 16, 10))


## Статус сети: текст показывается на экране «По сети».
func set_net_status(text: String) -> void:
	if net_status != null:
		net_status.text = text


## Кнопка ИГРАТЬ: хосту — когда напарник подключился, клиенту — нет (ждёт хоста).
func set_play_state(enabled: bool, text: String) -> void:
	if play_button != null:
		continue_button.visible = false   # в сети сюжет начинается сначала
		play_button.disabled = not enabled
		play_button.text = text


func _show_net() -> void:
	_show_panel(net_panel)


func _build_records() -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	column.add_child(_caption("Рекорды"))
	for key in ["best_wave", "best_kills", "runs", "total_kills"]:
		var row := HBoxContainer.new()
		var name_label := _label(_record_name(key), 22, TEXT)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		var value := _label("0", 22, GOLD)
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(value)
		column.add_child(row)
		rec_labels[key] = value

	column.add_child(_spacer(6))
	column.add_child(_caption("Открытия"))
	unlock_box = VBoxContainer.new()
	unlock_box.add_theme_constant_override("separation", 6)
	column.add_child(unlock_box)

	column.add_child(_spacer(6))
	var back := _button(column, "НАЗАД")
	back.pressed.connect(_show_main)
	return column


func _build_settings() -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)

	column.add_child(_caption("Сложность"))
	var drow := HBoxContainer.new()
	drow.add_theme_constant_override("separation", 8)
	column.add_child(drow)
	for i in SettingsScript.DIFFICULTY_NAMES.size():
		var db := _choice(SettingsScript.DIFFICULTY_NAMES[i])
		db.pressed.connect(_set_difficulty.bind(i))
		drow.add_child(db)
		difficulty_buttons.append(db)

	column.add_child(_caption("Графика"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	column.add_child(row)
	for i in SettingsScript.QUALITY_NAMES.size():
		var b := _choice(SettingsScript.QUALITY_NAMES[i])
		b.pressed.connect(_set_quality.bind(i))
		row.add_child(b)
		quality_buttons.append(b)
	var hint := _label("Тормозит — выберите НИЗКОЕ и перезапустите игру", 17, TEXT_DIM)
	column.add_child(hint)
	fps_button = _choice("СЧЁТЧИК FPS")
	fps_button.custom_minimum_size = Vector2(230, 58)
	fps_button.pressed.connect(_toggle_fps)
	column.add_child(fps_button)

	var sens_row := _slider_row(column, "Чувствительность", 0.4, 2.5, 0.05, SettingsScript.sensitivity)
	sens_label = sens_row[0]
	sens_row[1].value_changed.connect(_on_sensitivity)
	var vol_row := _slider_row(column, "Громкость", 0.0, 1.0, 0.05, SettingsScript.volume)
	vol_label = vol_row[0]
	vol_row[1].value_changed.connect(_on_volume)

	column.add_child(_spacer(6))
	var back := _button(column, "НАЗАД")
	back.pressed.connect(_show_main)
	# настроек много, на экране 720 пикселей по высоте они не влезают — прокручиваем
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(520, 470)
	scroll.add_child(column)
	return scroll


func _slider_row(parent: Control, text: String, lo: float, hi: float, step: float, value: float) -> Array:
	var box := VBoxContainer.new()
	parent.add_child(box)
	var head := _label(text, 20, TEXT)
	box.add_child(head)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.custom_minimum_size = Vector2(480, 40)
	box.add_child(s)
	return [head, s]


## Записи рекордов: вызывается из main при старте и после каждого раунда.
func set_records(d: Dictionary) -> void:
	rec_labels["best_wave"].text = str(d.get("best_wave", 0))
	rec_labels["best_kills"].text = str(d.get("best_kills", 0))
	rec_labels["runs"].text = str(d.get("runs", 0))
	rec_labels["total_kills"].text = str(d.get("total_kills", 0))
	for child in unlock_box.get_children():
		unlock_box.remove_child(child)
		child.queue_free()
	for u in d.get("unlocks", []):
		var text := str(u["text"])
		text = text.substr(0, 1).to_upper() + text.substr(1)
		var done: bool = u["done"]
		unlock_box.add_child(_label(("[открыто]  " if done else "[закрыто]  ") + text, 19, GOLD if done else TEXT_DIM))


func _record_name(key: String) -> String:
	match key:
		"best_wave":
			return "Лучшая волна"
		"best_kills":
			return "Лучший раунд, убийств"
		"runs":
			return "Раундов сыграно"
		_:
			return "Всего убито зомби"


## Кнопка меню. primary — главное действие (золотая заливка).
func _button(parent: Control, text: String, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(440, 68)
	b.add_theme_font_size_override("font_size", 26)
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_disabled_color", TEXT_DIM)
	var fill := FILL_PRIMARY if primary else FILL
	var hover := FILL_PRIMARY_HOVER if primary else FILL_HOVER
	b.add_theme_stylebox_override("normal", _box(fill, GOLD_DIM, 2, 12, 16, 10))
	b.add_theme_stylebox_override("hover", _box(hover, GOLD, 2, 12, 16, 10))
	b.add_theme_stylebox_override("pressed", _box(hover, GOLD, 3, 12, 16, 10))
	b.add_theme_stylebox_override("focus", _box(fill, GOLD, 2, 12, 16, 10))
	b.add_theme_stylebox_override("disabled", _box(Color(0.08, 0.08, 0.075, 0.9), Color(0.22, 0.22, 0.2), 2, 12, 16, 10))
	parent.add_child(b)
	return b


## Переключатель из нескольких вариантов (сложность, графика): выбранный подсвечен.
func _choice(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(150, 58)
	b.add_theme_font_size_override("font_size", 20)
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_pressed_color", Color(0.1, 0.08, 0.04))
	b.add_theme_stylebox_override("normal", _box(FILL, GOLD_DIM, 2, 10, 10, 8))
	b.add_theme_stylebox_override("hover", _box(FILL_HOVER, GOLD, 2, 10, 10, 8))
	b.add_theme_stylebox_override("pressed", _box(GOLD, GOLD, 2, 10, 10, 8))
	b.add_theme_stylebox_override("focus", _box(FILL, GOLD, 2, 10, 10, 8))
	return b


func _box(fill: Color, border: Color, bw: int, radius: int, margin_x: int, margin_y: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill
	sb.border_color = border
	sb.border_width_left = bw
	sb.border_width_right = bw
	sb.border_width_top = bw
	sb.border_width_bottom = bw
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.content_margin_left = margin_x
	sb.content_margin_right = margin_x
	sb.content_margin_top = margin_y
	sb.content_margin_bottom = margin_y
	return sb


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _caption(text: String) -> Label:
	return _label(text.to_upper(), 20, GOLD)


func _spacer(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(0, h)
	return c


func _show_panel(p: Control) -> void:
	main_panel.visible = (p == main_panel)
	net_panel.visible = (p == net_panel)
	records_panel.visible = (p == records_panel)
	settings_panel.visible = (p == settings_panel)


func _show_settings() -> void:
	_show_panel(settings_panel)
	_refresh()


func _show_records() -> void:
	_show_panel(records_panel)


func _show_main() -> void:
	_show_panel(main_panel)


func _set_difficulty(i: int) -> void:
	SettingsScript.difficulty = i
	_refresh()
	_changed()


func _set_quality(i: int) -> void:
	SettingsScript.quality = i
	SettingsScript.quality_manual = true  # дальше игра сама качество не меняет
	_refresh()
	_changed()


func _toggle_fps() -> void:
	SettingsScript.show_fps = not SettingsScript.show_fps
	_refresh()
	_changed()


func _on_sensitivity(v: float) -> void:
	SettingsScript.sensitivity = v
	_refresh()
	_changed()


func _on_volume(v: float) -> void:
	SettingsScript.volume = v
	_refresh()
	_changed()


func _refresh() -> void:
	for i in quality_buttons.size():
		quality_buttons[i].button_pressed = (i == SettingsScript.quality)
	for i in difficulty_buttons.size():
		difficulty_buttons[i].button_pressed = (i == SettingsScript.difficulty)
	fps_button.button_pressed = SettingsScript.show_fps
	sens_label.text = "Чувствительность: %d%%" % roundi(SettingsScript.sensitivity * 100.0)
	vol_label.text = "Громкость: %d%%" % roundi(SettingsScript.volume * 100.0)


func _changed() -> void:
	SettingsScript.save()
	settings_changed.emit()


func show_menu() -> void:
	visible = true
	_show_main()
	Input.emulate_mouse_from_touch = true


func hide_menu() -> void:
	visible = false
	Input.emulate_mouse_from_touch = false
