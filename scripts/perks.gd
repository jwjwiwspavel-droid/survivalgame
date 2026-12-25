extends CanvasLayer
## Выбор улучшения после волны: три случайные карточки.

signal chosen(id: String)

const PERKS := {
	"damage": ["УРОН +20%", "Все стволы бьют сильнее"],
	"reload": ["БЫСТРЫЕ РУКИ", "Перезарядка на 20% быстрее"],
	"mag": ["БОЛЬШОЙ МАГАЗИН", "+30% патронов в магазине"],
	"ammo": ["ЯЩИК ПАТРОНОВ", "Много запасных патронов"],
	"head": ["МЕТКИЙ ГЛАЗ", "Урон в голову ещё выше"],
	"vampire": ["ЖАЖДА ЖИЗНИ", "+4 здоровья за убийство"],
	"speed": ["ЛЁГКИЕ НОГИ", "Ходьба и бег +10%"],
	"armor": ["БРОНЕЖИЛЕТ", "Получаемый урон -15%"],
	"rest": ["ПРИВАЛ", "Полное здоровье, еда и вода"],
}

var row: HBoxContainer


func _ready() -> void:
	layer = 9
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 28)
	center.add_child(column)
	var title := Label.new()
	title.text = "ВОЛНА ОТБИТА — ВЫБЕРИТЕ УЛУЧШЕНИЕ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	column.add_child(title)
	row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	column.add_child(row)


func show_cards() -> void:
	for old in row.get_children():
		row.remove_child(old)
		old.queue_free()
	var ids := PERKS.keys()
	ids.shuffle()
	for i in 3:
		var id: String = ids[i]
		var b := Button.new()
		b.text = "%s\n\n%s" % [PERKS[id][0], PERKS[id][1]]
		b.custom_minimum_size = Vector2(320, 220)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_font_size_override("font_size", 22)
		b.disabled = true
		b.pressed.connect(func(): chosen.emit(id))
		row.add_child(b)
	visible = true
	# небольшая задержка, чтобы не выбрать случайно пальцем, который стрелял
	await get_tree().create_timer(0.7, true).timeout
	for b in row.get_children():
		b.disabled = false
