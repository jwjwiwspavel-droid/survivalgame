extends Node3D
## Сборка мира: город, игрок, день и ночь, выживание, оружие, зомби, предметы, интерфейс.

const PlayerScript := preload("res://scripts/player.gd")
const MeshKit := preload("res://scripts/meshkit.gd")
const DayNightScript := preload("res://scripts/day_night.gd")
const TouchScript := preload("res://scripts/touch_controls.gd")
const SurvivalScript := preload("res://scripts/survival.gd")
const WeaponScript := preload("res://scripts/weapon.gd")
const SpawnerScript := preload("res://scripts/zombie_spawner.gd")
const RifleScript := preload("res://scripts/rifle.gd")
const ShotgunScript := preload("res://scripts/shotgun.gd")
const ChestScript := preload("res://scripts/chest.gd")
const AkmScript := preload("res://scripts/akm.gd")
const PickupScript := preload("res://scripts/pickup.gd")
const FxScript := preload("res://scripts/fx.gd")
const PerksScript := preload("res://scripts/perks.gd")
const RECORD_PATH := "user://record.cfg"
const MusicScript := preload("res://scripts/music.gd")
const StoryScript := preload("res://scripts/story.gd")
const AirdropScript := preload("res://scripts/airdrop.gd")
const NetScript := preload("res://scripts/net.gd")
const RemotePlayerScript := preload("res://scripts/remote_player.gd")
const BlastScript := preload("res://scripts/blast.gd")
const StoryUiScript := preload("res://scripts/story_ui.gd")
const AmbienceScript := preload("res://scripts/ambience.gd")
# в какое время суток продолжается игра с каждой главы
const CHAPTER_HOURS := [8.0, 13.0, 17.5, 19.6, 21.0]
const Netlink := preload("res://scripts/netlink.gd")
# сброс припасов: интервал между ящиками, секунд
const AIRDROP_MIN := 100.0
const AIRDROP_MAX := 160.0
# очки за убийство по типам: сложные зомби стоят дороже
const REWARD := {"normal": 1, "runner": 2, "soldier": 2, "bloater": 3, "mutant": 5, "boss": 25}
# бонус за зачистку волны: WAVE_BONUS_BASE + WAVE_BONUS_STEP * номер волны
const WAVE_BONUS_BASE := 4
const WAVE_BONUS_STEP := 2
# открытия между сессиями: по числу прожитых раундов и всех убитых зомби
const UNLOCKS := [
	{"runs": 2, "bank": 10, "text": "запас выжившего: 10 очков на старте"},
	{"kills": 100, "grenades": 1, "text": "старый ящик: граната на старте"},
	{"kills": 300, "traps": 1, "text": "моток проволоки: растяжка на старте"},
]
const HudScript := preload("res://scripts/hud.gd")
const CityScript := preload("res://scripts/city_scenery.gd")
const MainMenuScript := preload("res://scripts/main_menu.gd")
const ImpactsScript := preload("res://scripts/impacts.gd")
const ShopStandScript := preload("res://scripts/shop_stand.gd")
const BarrelScript := preload("res://scripts/barrel.gd")
const GrenadeScript := preload("res://scripts/grenade.gd")
const MAX_GRENADES := 6
const GRENADE_PRICE := 10
const GRENADE_PACK_PRICE := 25
const TripwireScript := preload("res://scripts/tripwire.gd")
const BarricadeScript := preload("res://scripts/barricade.gd")
const WINDOW_MAX := 3
const WINDOW_COST := [5, 10, 20]   # очки: заколотить, укрепить доски, поставить прутья
const WINDOW_ACTIONS := ["ЗАКОЛОТИТЬ ОКНО", "УКРЕПИТЬ ДОСКИ", "ПОСТАВИТЬ ПРУТЬЯ"]
const WINDOW_RANGE := 2.6
const MAX_TRAPS := 4
const TRAP_PRICE := 12
const SettingsScript := preload("res://scripts/settings.gd")
const WeatherScript := preload("res://scripts/weather.gd")
const CitySoundsScript := preload("res://scripts/city_sounds.gd")
const Hearing := preload("res://scripts/hearing.gd")

var player
var day_night
var city
var survival
var weapon
var weapons: Array = []
var chests: Array = []
var house_loot: Array = []
var spawner
var weather
var city_sounds
var touch
var hud
var flashlight: SpotLight3D
var clock_label: Label
var menu_layer: CanvasLayer
var menu_title: Label
var resume_button: Button
var dead := false
var perks
var vampire := 0.0
var best_wave := 0
var best_kills := 0
var lifetime_kills := 0    # все убитые зомби за все раунды
var lifetime_runs := 0     # сколько раундов сыграно
var unlock_msg := ""       # что открыто на этот запуск, показываем при старте
var music
var story
var net                        # сеть: игра на двоих по Wi-Fi (net.gd)
var remote                     # второй игрок: аватар, или null
var airdrops: Array = []
var airdrop_timer := 110.0
var objective_label: Label
var story_ui
var ui_layer: CanvasLayer     # HUD, кнопки и подписи: прячется на время вступления и концовки
var journal_button: Button
var restart_button: Button
var in_ending := false        # идёт концовка: игрок неуязвим
var main_menu
var impacts
var bank := 0          # очки за убийства, тратятся в лавке
var grenades := 0
var traps := 0
var barricades: Array = []
var hint_label: Label
var flash_msg := ""
var flash_t := 0.0
var wounded_seen := false
var district_now := "city"
const DISTRICT_NOTES := {
	"hospital": "Больница: здесь бродят раздутые и мутанты",
	"park": "Парк: здесь быстрые бегуны",
	"garage": "Гараж: здесь военные зомби",
}
var last_hour := 8.0        # для смены суток: на рассвете лут снова появляется
var sheltered := false      # игрок ночью в укреплённом доме
var shop_layer: CanvasLayer
var shop_bank: Label
var shop_msg: Label
var grenade_label: Label
var shop_open := false
var started := false
const SLOW_FPS := 24.0   # ниже — считаем, что телефон не тянет
var fps_time := 0.0
var fps_frames := 0
var fps_skip := 5.0      # первые секунды не считаем: идёт загрузка
var step_noise_t := 0.0


func _ready() -> void:
	DisplayServer.screen_set_orientation(DisplayServer.SCREEN_LANDSCAPE)
	SettingsScript.load_settings()
	MeshKit.detail = 0.6 if SettingsScript.quality == 0 else 1.0  # до сборки моделей
	SettingsScript.apply_audio()
	seed(12345)  # город всегда одинаковый
	day_night = DayNightScript.new()
	add_child(day_night)

	city = CityScript.new()
	city.day_night = day_night
	add_child(city)
	city.build()
	randomize()  # дальше случайно: предметы и зомби

	survival = SurvivalScript.new()
	add_child(survival)

	player = PlayerScript.new()
	player.position = Vector3(0, 1, 0)
	add_child(player)
	player.survival = survival

	for gun_script in [WeaponScript, RifleScript, AkmScript, ShotgunScript]:
		var w = gun_script.new()
		add_child(w)
		w.setup(player, player.camera)
		weapons.append(w)
	for i in range(1, weapons.size()):
		weapons[i].set_active(false)
	weapon = weapons[0]
	player.weapon = weapon

	flashlight = SpotLight3D.new()
	flashlight.light_color = Color(1.0, 0.95, 0.84)
	flashlight.light_energy = 5.5
	flashlight.spot_range = 28.0
	flashlight.spot_angle = 33.0
	flashlight.spot_attenuation = 0.6
	flashlight.spot_angle_attenuation = 0.7
	flashlight.visible = false
	player.camera.add_child(flashlight)

	spawner = SpawnerScript.new()
	add_child(spawner)
	spawner.setup(player, day_night)
	spawner.city = city

	weather = WeatherScript.new()
	weather.follow = player.camera
	weather.day_night = day_night
	weather.city = city
	weather.spawner = spawner
	add_child(weather)

	city_sounds = CitySoundsScript.new()
	city_sounds.player = player
	city_sounds.city = city
	city_sounds.day_night = day_night
	add_child(city_sounds)

	impacts = ImpactsScript.new()
	add_child(impacts)
	day_night.follow = player.camera
	var fx = FxScript.new()
	fx.player = player
	fx.spawner = spawner
	add_child(fx)

	var ambience = AmbienceScript.new()
	ambience.player = player
	ambience.fires = city.fires
	add_child(ambience)

	_load_record()
	_place_chests()
	_place_world_props()
	_fill_houses()
	_place_barricades()
	_build_ui()
	hud.player = player
	hud.chests = chests
	hud.houses = city.houses
	hud.best_wave = best_wave
	hud.best_kills = best_kills
	perks = PerksScript.new()
	add_child(perks)
	perks.chosen.connect(_on_perk)
	spawner.wave_cleared.connect(_on_wave_cleared)
	spawner.zombie_killed.connect(_on_zombie_killed)
	net = NetScript.new()
	net.name = "Net"   # одинаковое имя на обоих компьютерах: по нему работают сетевые вызовы
	net.main = self
	add_child(net)
	net.status.connect(_on_net_status)
	net.connected_changed.connect(_on_net_connected)
	net.session_lost.connect(_on_net_lost)
	# сюжет: пять глав, правила в story.gd, всё на экране — в story_ui.gd
	story = StoryScript.new()
	story.player = player
	story.city = city
	story.spawner = spawner
	story.net = net
	add_child(story)
	story.setup()
	story_ui = StoryUiScript.new()
	story_ui.story = story
	story_ui.day_night = day_night
	add_child(story_ui)
	story.message.connect(_on_story_message)
	story.say.connect(story_ui.say)
	story.chapter_started.connect(story_ui.show_chapter)
	story.supply.connect(_place_airdrop)
	story.ended.connect(_on_story_ended)
	story_ui.intro_finished.connect(_begin_story)
	story_ui.continue_pressed.connect(_end_continue)
	story_ui.restart_pressed.connect(_restart)
	story_ui.set_shown(false)
	music = MusicScript.new()
	music.spawner = spawner
	music.day_night = day_night
	add_child(music)
	spawner.wave_started.connect(_on_wave_started)
	_build_menu()
	_build_shop()
	main_menu = MainMenuScript.new()
	add_child(main_menu)
	main_menu.play_requested.connect(_on_play)
	main_menu.continue_requested.connect(_on_continue)
	main_menu.net_host_requested.connect(_net_host)
	main_menu.net_join_requested.connect(_net_join)
	main_menu.settings_changed.connect(_apply_settings)
	main_menu.set_records(_menu_records())
	main_menu.set_save(StoryScript.load_save()["stage"])
	_apply_settings()
	touch.visible = false
	get_tree().paused = true  # игра ждёт в меню
	# кнопка «Назад» на Android открывает паузу, а не закрывает игру
	get_tree().quit_on_go_back = false


## Сундуки стоят вдоль обеих главных улиц, по очереди на разных сторонах, лицом к дороге.
func _place_chests() -> void:
	for arm in 4:
		var dir := 1.0 if arm % 2 == 0 else -1.0
		for i in 6:
			var along := (12.0 + i * 19.0) * dir
			var side := 8.2 if (i + arm) % 2 == 0 else -8.2
			var chest = ChestScript.new()
			if arm < 2:
				chest.position = Vector3(side, 0.0, along)
				chest.rotation.y = -PI * 0.5 if side > 0.0 else PI * 0.5
			else:
				chest.position = Vector3(along, 0.0, side)
				chest.rotation.y = PI if side > 0.0 else 0.0
			add_child(chest)
			chests.append(chest)


func _on_wave_started(number: int) -> void:
	if number <= 1:
		return
	# новая волна — сундуки вдали от игрока снова полные
	for chest in chests:
		if chest.global_position.distance_to(player.global_position) > 8.0:
			chest.refill()
	for slot in house_loot:
		if not is_instance_valid(slot["node"]) and slot["pos"].distance_to(player.global_position) > 8.0:
			_drop_loot(slot)


## В каждом открытом доме — сундук у дальней стены и два предмета на полу.
func _fill_houses() -> void:
	for house in city.houses:
		var chest = ChestScript.new()
		chest.trigger_radius = 1.2
		chest.position = house["chest"]
		var face: Vector3 = house["face"]
		chest.rotation.y = atan2(face.x, face.z)
		add_child(chest)
		chests.append(chest)
		for pos in house["loot"]:
			var slot := {"pos": pos, "node": null}
			house_loot.append(slot)
			_drop_loot(slot)


## Окна домов: половина заколочена с начала игры, остальные открыты и их можно заколотить.
func _place_barricades() -> void:
	for h in city.houses:
		var list: Array = []
		for w in h["windows"]:
			var b = BarricadeScript.new()
			var n: Vector3 = w["n"]
			b.position = w["pos"]
			b.rotation.y = atan2(n.x, n.z)   # доски лежат в плоскости стены
			add_child(b)
			b.set_level(1 if randf() < 0.5 else 0)
			list.append(b)
			barricades.append(b)
		h["barricades"] = list


## На рассвете: пустые места с лутом и сундуки вдали от игрока снова наполняются.
func _dawn_refill() -> void:
	for slot in house_loot:
		if not is_instance_valid(slot["node"]) and slot["pos"].distance_to(player.global_position) > 8.0:
			_drop_loot(slot)
	for chest in chests:
		if chest.global_position.distance_to(player.global_position) > 8.0:
			chest.refill()


## Дом, в котором игрок стоит и все окна укреплены (уровень 2 и выше), или null.
func _shelter_house():
	var p := Vector2(player.global_position.x, player.global_position.z)
	for h in city.houses:
		if not (h["rect"] as Rect2).has_point(p):
			continue
		for b in h["barricades"]:
			if b.level < 2:
				return null
		return h
	return null


## Ближайшее окно в пределах досягаемости, или null.
func nearest_window():
	var best = null
	var best_d := WINDOW_RANGE
	for b in barricades:
		var d := Vector2(b.global_position.x - player.global_position.x, b.global_position.z - player.global_position.z).length()
		if d < best_d:
			best_d = d
			best = b
	return best


## Заколачивание и укрепление окна за очки.
func repair_window() -> void:
	if dead or not started or shop_open or menu_layer.visible or perks.visible or get_tree().paused:
		return
	var b = nearest_window()
	if b == null or b.level >= WINDOW_MAX:
		return
	var cost: int = WINDOW_COST[b.level]
	if bank < cost:
		_flash("Не хватает очков: нужно %d" % cost)
		return
	bank -= cost
	b.set_level(b.level + 1)
	_flash("Готово: %s" % WINDOW_ACTIONS[b.level - 1].to_lower())
	_refresh_hud_counts()


func _flash(text: String, seconds: float = 2.0) -> void:
	flash_msg = text
	flash_t = seconds


func _drop_loot(slot: Dictionary) -> void:
	var kinds := ["food", "water", "medkit", "ammo", "ammo", "bandage"]
	var p = PickupScript.new()
	p.kind = kinds[randi() % kinds.size()]
	p.position = slot["pos"]
	add_child(p)
	slot["node"] = p


# ---------- сюжет и концовка ----------

func _on_story_message(text: String, seconds: float) -> void:
	_flash(text, seconds)


## Концовка: камера уходит за вертолётом, зомби и интерфейс убираются.
func _on_story_ended(all_pages: bool) -> void:
	if dead:
		return
	in_ending = true
	touch.reset_controls()
	_close_shop_silently()
	perks.visible = false
	get_tree().paused = false
	_show_game_ui(false)
	player.camera.visible = false   # оружие в руках не должно висеть в кадре
	if not net.connected:
		spawner.set_process(false)
		for z in spawner.pool:
			z.deactivate()
	story.heli.take_off()
	var stats := "Убито зомби: %d    волна: %d    страниц дневника: %d из %d" % [
		spawner.kills, spawner.wave, story.pages, story.Text.DIARY.size()]
	story_ui.play_ending(all_pages, stats)


func _end_continue() -> void:
	in_ending = false
	player.camera.visible = true
	player.camera.current = true
	_show_game_ui(true)
	if not Netlink.is_client():
		spawner.set_process(true)


func _close_shop_silently() -> void:
	shop_open = false
	shop_layer.visible = false


func _show_game_ui(on: bool) -> void:
	ui_layer.visible = on
	touch.visible = on


# ---------- айрдропы ----------

## Таймер сбросов: через случайный интервал ящик падает недалеко от игрока.
func _update_airdrops(delta: float) -> void:
	if not started or dead or get_tree().paused:
		return
	# сбросы назначает хост; клиент получает их по сети
	if not Netlink.is_client():
		airdrop_timer -= delta
		if airdrop_timer <= 0.0:
			airdrop_timer = randf_range(AIRDROP_MIN, AIRDROP_MAX)
			_spawn_airdrop()
	for a in airdrops.duplicate():
		if not is_instance_valid(a):
			airdrops.erase(a)
		elif a.opened:
			_airdrop_reward()
			airdrops.erase(a)
			a.consume()


func _spawn_airdrop() -> void:
	var pt: Vector3 = spawner._find_street_point(player.global_position)
	_place_airdrop(pt)
	if net.connected:
		net.send_airdrop(pt)


## Ящик падает в точке pt. В сети такой же ящик есть и у второго игрока: каждый забирает свой.
func _place_airdrop(pt: Vector3) -> void:
	var a = AirdropScript.new()
	a.player = player
	a.tree_ref = get_tree()
	add_child(a)
	a.global_position = Vector3(pt.x, AirdropScript.DROP_HEIGHT, pt.z)
	airdrops.append(a)
	_flash("Сброс припасов: ящик падает неподалёку", 4.0)


func _airdrop_reward() -> void:
	player.apply_item("ammo")
	player.apply_item("ammo")
	player.apply_item("medkit")
	player.apply_item("bandage")
	grenades = mini(MAX_GRENADES, grenades + 2)
	bank += 20
	_refresh_hud_counts()
	_flash("Припасы: патроны, аптечка, бинт, 2 гранаты, +20 очков", 4.0)


## Строка для HUD: расстояние до приземлившегося ящика.
func _airdrop_line() -> String:
	for a in airdrops:
		if is_instance_valid(a) and a.landed and not a.opened:
			var d := Vector2(a.global_position.x - player.global_position.x, a.global_position.z - player.global_position.z).length()
			return "\nСБРОС ПРИПАСОВ: %d м" % int(d)
	return ""

# ---------- улучшения и рекорд ----------

func _on_wave_cleared(number: int) -> void:
	if dead:
		return
	var bonus: int = WAVE_BONUS_BASE + WAVE_BONUS_STEP * number
	bank += bonus
	_refresh_hud_counts()
	_flash("Волна %d зачищена: +%d очков" % [number, bonus])
	if net.connected and net.role == Netlink.ROLE_HOST:
		net.send_wave(number, bonus)
	await get_tree().create_timer(1.2, false).timeout
	if dead or menu_layer.visible:
		return
	touch.reset_controls()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Input.emulate_mouse_from_touch = true
	_set_paused(true)
	perks.show_cards()


func _on_perk(id: String) -> void:
	match id:
		"damage":
			for w in weapons:
				w.damage *= 1.2
		"reload":
			for w in weapons:
				w.time_full *= 0.8
				w.time_tactical *= 0.8
		"mag":
			for w in weapons:
				w.mag_size = int(ceil(w.mag_size * 1.3))
		"ammo":
			weapon.add_ammo(40)
		"head":
			for w in weapons:
				w.head_mult += 0.75
		"vampire":
			vampire += 4.0
		"speed":
			player.speed_mult += 0.1
		"armor":
			survival.armor_mult *= 0.85
		"rest":
			survival.heal(100.0)
			survival.eat(100.0)
			survival.drink(100.0)
	perks.visible = false
	Input.emulate_mouse_from_touch = false
	get_tree().paused = false


func _on_zombie_killed(kind: String, shooter: int = 1) -> void:
	var reward: int = REWARD.get(kind, 1)
	if shooter != 1 and net.connected:
		# зомби убил второй игрок: очки получает он
		net.send_reward(reward)
		return
	bank += reward
	_refresh_hud_counts()
	if vampire > 0.0 and survival.health > 0.0:
		survival.heal(vampire)


func _load_record() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(RECORD_PATH) == OK:
		best_wave = cfg.get_value("record", "wave", 0)
		best_kills = cfg.get_value("record", "kills", 0)
		lifetime_kills = cfg.get_value("record", "total_kills", 0)
		lifetime_runs = cfg.get_value("record", "runs", 0)
	# открытия: бонусы на старте этого запуска
	var un := unlocks_for(lifetime_runs, lifetime_kills)
	bank += un["bank"]
	grenades += un["grenades"]
	traps += un["traps"]
	var names: Array = un["names"]
	if not names.is_empty():
		var text := "Открыто: "
		for i in names.size():
			text += ("; " if i > 0 else "") + str(names[i])
		unlock_msg = text


## Данные для экрана рекордов в меню.
func _menu_records() -> Dictionary:
	var unlocks: Array = []
	for u in UNLOCKS:
		var done := lifetime_runs >= int(u.get("runs", 0)) and lifetime_kills >= int(u.get("kills", 0))
		unlocks.append({"text": u["text"], "done": done})
	return {"best_wave": best_wave, "best_kills": best_kills, "runs": lifetime_runs, "total_kills": lifetime_kills, "unlocks": unlocks}


## Какие открытия доступны при данном опыте. Возвращает бонусы и названия.
func unlocks_for(runs: int, kills: int) -> Dictionary:
	var result := {"bank": 0, "grenades": 0, "traps": 0, "names": []}
	for u in UNLOCKS:
		var ok := true
		if u.has("runs") and runs < int(u["runs"]):
			ok = false
		if u.has("kills") and kills < int(u["kills"]):
			ok = false
		if ok:
			result["bank"] += int(u.get("bank", 0))
			result["grenades"] += int(u.get("grenades", 0))
			result["traps"] += int(u.get("traps", 0))
			result["names"].append(u["text"])
	return result


func _save_record() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("record", "wave", maxi(best_wave, spawner.wave))
	cfg.set_value("record", "kills", maxi(best_kills, spawner.kills))
	# раунд закончен: копим статистику для открытий
	lifetime_kills += spawner.kills
	lifetime_runs += 1
	cfg.set_value("record", "total_kills", lifetime_kills)
	cfg.set_value("record", "runs", lifetime_runs)
	if main_menu != null:
		main_menu.set_records(_menu_records())
	cfg.save(RECORD_PATH)


func switch_weapon() -> void:
	weapon.set_active(false)
	weapon = weapons[(weapons.find(weapon) + 1) % weapons.size()]
	weapon.set_active(true)
	player.weapon = weapon
	hud.weapon = weapon


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.visible = false   # появится с началом игры
	add_child(layer)
	# цель сюжета — под волной, по центру сверху
	objective_label = Label.new()
	objective_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	objective_label.offset_left = -360.0
	objective_label.offset_right = 360.0
	objective_label.offset_top = 84.0
	objective_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	objective_label.add_theme_font_size_override("font_size", 20)
	objective_label.add_theme_color_override("font_color", Color(0.92, 0.82, 0.55))
	objective_label.add_theme_color_override("font_outline_color", Color.BLACK)
	objective_label.add_theme_constant_override("outline_size", 5)
	layer.add_child(objective_label)
	ui_layer = layer

	hud = HudScript.new()
	hud.survival = survival
	hud.weapon = weapon
	hud.spawner = spawner
	hud.process_mode = Node.PROCESS_MODE_ALWAYS
	layer.add_child(hud)

	touch = TouchScript.new()
	layer.add_child(touch)
	touch.move_changed.connect(func(v: Vector2): player.move_input = v)
	touch.look.connect(player.rotate_look)
	touch.jump_pressed.connect(player.jump)
	touch.crouch_toggled.connect(player.set_crouch)
	touch.reload_pressed.connect(func(): weapon.start_reload())
	touch.weapon_pressed.connect(switch_weapon)
	touch.grenade_pressed.connect(throw_grenade)
	touch.trap_pressed.connect(place_trap)
	touch.repair_pressed.connect(repair_window)
	touch.sprint_changed.connect(func(on: bool): player.sprint_held = on)
	touch.pause_pressed.connect(_open_menu)
	player.crouch_state_changed.connect(touch.set_crouch_state)
	touch.flashlight_toggled.connect(func(on: bool): flashlight.visible = on)

	clock_label = Label.new()
	clock_label.position = Vector2(20, 14)
	clock_label.add_theme_font_size_override("font_size", 26)
	clock_label.add_theme_color_override("font_outline_color", Color.BLACK)
	clock_label.add_theme_constant_override("outline_size", 6)
	layer.add_child(clock_label)


## Если игра долго идёт медленно, сама снижает графику (пока игрок не выбрал её вручную).
func _watch_fps(delta: float) -> void:
	if SettingsScript.quality_manual or SettingsScript.quality == 0:
		return
	if not started or dead or menu_layer.visible or main_menu.visible or shop_open or perks.visible:
		fps_time = 0.0
		fps_frames = 0
		return
	if fps_skip > 0.0:
		fps_skip -= delta
		return
	fps_time += delta
	fps_frames += 1
	if fps_time < 6.0:
		return
	var fps := fps_frames / fps_time
	fps_time = 0.0
	fps_frames = 0
	if fps >= SLOW_FPS:
		return
	SettingsScript.quality -= 1
	SettingsScript.save()
	_apply_settings()
	fps_skip = 4.0
	_flash("Игра тормозит: графика снижена до «%s»" % SettingsScript.QUALITY_NAMES[SettingsScript.quality], 4.0)


func _process(delta: float) -> void:
	_watch_fps(delta)
	if grenade_label:
		_refresh_hud_counts()
	if clock_label:
		clock_label.text = "%s  %s%s" % [day_night.get_time_string(), "НОЧЬ" if day_night.is_night() else "ДЕНЬ",
				"   РАНА НОГИ" if player.leg_wound else ""]

	# рассвет: днём снова можно собирать лут и открывать сундуки
	var hour: float = day_night.time_of_day
	if last_hour < 6.0 and hour >= 6.0:
		_dawn_refill()
	last_hour = hour

	# ночью в укреплённом доме игрок восстанавливает силы: зомби снаружи его не видят
	sheltered = day_night.is_night() and _shelter_house() != null
	player.concealed = sheltered
	if sheltered:
		survival.heal(6.0 * delta)

	if in_ending:
		survival.health = 100.0
		return
	if survival.health <= 0.0:
		if not dead:
			dead = true
			if net.connected:
				net.send_dead()
			perks.visible = false
			music.enabled = false
			story.active = false
			story_ui.clear_radio()
			story_ui.set_shown(false)
			touch.visible = false
			_save_record()
			_open_menu()
		return

	_update_hint(delta)
	_update_airdrops(delta)
	objective_label.text = ("ЦЕЛЬ: " + story.objective() if story.active else "") + _airdrop_line()

	step_noise_t -= delta
	if step_noise_t <= 0.0:
		step_noise_t = 0.35
		_player_noise()

	if touch.shoot_held:
		weapon.try_shoot()
	weapon.aiming = touch.aim_on
	var fov_target := 45.0 if touch.aim_on else 75.0
	player.camera.fov = lerpf(player.camera.fov, fov_target, 10.0 * delta)


## Подсказка у окна или короткое сообщение о покупке — по центру внизу экрана.
func _update_hint(delta: float) -> void:
	# кнопка ОКНО на сенсорном экране — только рядом с окном, которое ещё можно укрепить
	var near = nearest_window() if started and not dead else null
	touch.set_action_visible("repair", near != null and near.level < WINDOW_MAX)
	# при входе в особый район — короткая подсказка, какие здесь зомби
	var d: String = city.district_at(player.global_position)
	if d != district_now:
		district_now = d
		if d != "city":
			_flash(DISTRICT_NOTES[d])
	# один раз сообщаем о ране, когда она появилась
	if player.leg_wound and not wounded_seen:
		wounded_seen = true
		_flash("Рана на ноге: бежать нельзя, нужен бинт")
	elif not player.leg_wound:
		wounded_seen = false
	if flash_t > 0.0:
		flash_t -= delta
		hint_label.text = flash_msg
		return
	var b = nearest_window() if started and not dead else null
	if b == null or b.level >= WINDOW_MAX:
		hint_label.text = "УКРЫТИЕ: ночью здесь тебя не видно, силы восстанавливаются" if sheltered else ""
		return
	hint_label.text = "%s: %d очков  (кнопка ОКНО или E)" % [WINDOW_ACTIONS[b.level], WINDOW_COST[b.level]]


## Шаги игрока тоже слышны: бегом — далеко, пригнувшись — почти незаметно, стоя — тихо.
func _player_noise() -> void:
	var v := Vector2(player.velocity.x, player.velocity.z).length()
	if v < 0.6 or not player.is_on_floor():
		return
	var radius := 8.0
	if player.crouching:
		radius = 2.5
	elif v > 5.0:
		radius = 16.0
	Hearing.emit(get_tree(), player.global_position, radius)


func _unhandled_input(event: InputEvent) -> void:
	# отладка на ПК: клавиша T перематывает время на 3 часа
	var key := event as InputEventKey
	if key != null and key.pressed and not key.echo:
		match key.keycode:
			KEY_ESCAPE:
				_open_menu()
			KEY_R:
				weapon.start_reload()
			KEY_Q:
				switch_weapon()
			KEY_G:
				throw_grenade()
			KEY_H:
				place_trap()
			KEY_E:
				repair_window()
			KEY_F:
				flashlight.visible = not flashlight.visible
	if key != null and key.pressed and key.keycode == KEY_T:
		day_night.time_of_day = fposmod(day_night.time_of_day + 3.0, 24.0)


# ---------- меню паузы и экран гибели ----------

func _build_menu() -> void:
	menu_layer = CanvasLayer.new()
	menu_layer.layer = 10
	menu_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	menu_layer.visible = false
	add_child(menu_layer)

	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.45)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_layer.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_layer.add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	center.add_child(column)

	menu_title = Label.new()
	menu_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_title.add_theme_font_size_override("font_size", 40)
	column.add_child(menu_title)
	resume_button = _menu_button(column, "ПРОДОЛЖИТЬ")
	resume_button.pressed.connect(_close_menu)
	journal_button = _menu_button(column, "ДНЕВНИК КАТИ")
	journal_button.pressed.connect(func(): story_ui.open_journal(story.pages))
	restart_button = _menu_button(column, "В ГЛАВНОЕ МЕНЮ")
	restart_button.pressed.connect(_restart)


func _menu_button(parent: Control, text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(340, 76)
	b.add_theme_font_size_override("font_size", 26)
	parent.add_child(b)
	return b


func _open_menu() -> void:
	if not started or menu_layer.visible or (perks.visible and not dead) or story_ui.in_scene():
		return
	touch.reset_controls()
	# на экране гибели надпись рисует HUD, поэтому заголовок пустой
	menu_title.text = " \n \n " if dead else "ПАУЗА"
	resume_button.visible = not dead
	journal_button.visible = not dead
	journal_button.text = "ДНЕВНИК КАТИ  %d из %d" % [story.pages, story.Text.DIARY.size()]
	menu_layer.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Input.emulate_mouse_from_touch = true  # чтобы кнопки меню нажимались пальцем
	_set_paused(true)


## Бочки у дороги и прилавки с гранатами.
func _place_world_props() -> void:
	for pos in [Vector3(4.6, 0, -20), Vector3(-4.6, 0, 40), Vector3(4.6, 0, 48), Vector3(-4.6, 0, -58),
			Vector3(4.6, 0, -64), Vector3(20, 0, 4.6), Vector3(-44, 0, -4.6), Vector3(70, 0, 4.6), Vector3(-22, 0, -4.6)]:
		var b = BarrelScript.new()
		b.position = pos
		add_child(b)
	for pos in [Vector3(-5.2, 0, 10), Vector3(5.2, 0, -30), Vector3(5.2, 0, 60), Vector3(-5.2, 0, -75)]:
		var st = ShopStandScript.new()
		st.position = pos
		st.rotation.y = PI * 0.5 if pos.x < 0.0 else -PI * 0.5
		add_child(st)
		st.entered.connect(open_shop)


func _build_shop() -> void:
	shop_layer = CanvasLayer.new()
	shop_layer.layer = 12
	shop_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	shop_layer.visible = false
	add_child(shop_layer)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shop_layer.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	shop_layer.add_child(center)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	center.add_child(column)
	var title := Label.new()
	title.text = "ЛАВКА"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	column.add_child(title)
	shop_bank = Label.new()
	shop_bank.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shop_bank.add_theme_font_size_override("font_size", 24)
	column.add_child(shop_bank)
	var one := _menu_button(column, "1 граната — %d очков" % GRENADE_PRICE)
	one.pressed.connect(_buy.bind(1, GRENADE_PRICE))
	var pack := _menu_button(column, "3 гранаты — %d очков" % GRENADE_PACK_PRICE)
	pack.pressed.connect(_buy.bind(3, GRENADE_PACK_PRICE))
	var trap_btn := _menu_button(column, "1 растяжка — %d очков" % TRAP_PRICE)
	trap_btn.pressed.connect(_buy_trap)
	shop_msg = Label.new()
	shop_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shop_msg.add_theme_font_size_override("font_size", 20)
	column.add_child(shop_msg)
	var close := _menu_button(column, "ЗАКРЫТЬ")
	close.pressed.connect(_close_shop)

	hint_label = Label.new()
	# по центру, ниже середины экрана: якоря, чтобы не зависеть от размера окна
	hint_label.anchor_left = 0.5
	hint_label.anchor_right = 0.5
	hint_label.anchor_top = 0.62
	hint_label.anchor_bottom = 0.62
	hint_label.offset_left = -300.0
	hint_label.offset_right = 300.0
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint_label.add_theme_font_size_override("font_size", 22)
	hint_label.add_theme_color_override("font_color", Color(1, 0.95, 0.7))
	hint_label.add_theme_color_override("font_outline_color", Color.BLACK)
	hint_label.add_theme_constant_override("outline_size", 6)
	ui_layer.add_child(hint_label)

	grenade_label = Label.new()
	grenade_label.position = Vector2(20, 208)
	grenade_label.add_theme_font_size_override("font_size", 18)
	grenade_label.add_theme_color_override("font_color", Color(1, 0.9, 0.6))
	grenade_label.add_theme_color_override("font_outline_color", Color.BLACK)
	grenade_label.add_theme_constant_override("outline_size", 5)
	ui_layer.add_child(grenade_label)
	_refresh_hud_counts()


func _refresh_hud_counts() -> void:
	if grenade_label != null:
		grenade_label.text = "ГРАНАТЫ: %d    РАСТЯЖКИ: %d    ОЧКИ: %d" % [grenades, traps, bank]


func open_shop(_stand = null) -> void:
	if shop_open or dead or not started or menu_layer.visible or perks.visible:
		return
	shop_open = true
	touch.reset_controls()
	touch.visible = false
	shop_msg.text = ""
	shop_bank.text = _shop_status()
	shop_layer.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Input.emulate_mouse_from_touch = true
	_set_paused(true)


func _close_shop() -> void:
	shop_open = false
	shop_layer.visible = false
	Input.emulate_mouse_from_touch = false
	touch.visible = true
	get_tree().paused = false
	_refresh_hud_counts()


func _buy(count: int, price: int) -> void:
	if grenades + count > MAX_GRENADES:
		shop_msg.text = "Больше %d гранат не унести" % MAX_GRENADES
	elif bank < price:
		shop_msg.text = "Не хватает очков: нужно %d" % price
	else:
		bank -= price
		grenades += count
		shop_msg.text = "Куплено: %d" % count
	shop_bank.text = _shop_status()


func throw_grenade() -> void:
	if dead or not started or shop_open or menu_layer.visible or perks.visible or get_tree().paused:
		return
	if grenades <= 0:
		return
	grenades -= 1
	var g = GrenadeScript.new()
	add_child(g)
	var dir: Vector3 = -player.camera.global_transform.basis.z
	dir.y += 0.12
	g.throw(player.camera.global_position, dir.normalized())
	_refresh_hud_counts()


func _buy_trap() -> void:
	if traps >= MAX_TRAPS:
		shop_msg.text = "Больше %d растяжек не унести" % MAX_TRAPS
	elif bank < TRAP_PRICE:
		shop_msg.text = "Не хватает очков: нужно %d" % TRAP_PRICE
	else:
		bank -= TRAP_PRICE
		traps += 1
		shop_msg.text = "Куплено: растяжка"
	shop_bank.text = _shop_status()


func _shop_status() -> String:
	return "Очки: %d    Гранаты: %d из %d    Растяжки: %d из %d" % [bank, grenades, MAX_GRENADES, traps, MAX_TRAPS]


## Растяжка ставится на землю в двух метрах перед игроком, поперёк взгляда.
func place_trap() -> void:
	if dead or not started or shop_open or menu_layer.visible or perks.visible or get_tree().paused:
		return
	if traps <= 0:
		return
	traps -= 1
	var fwd: Vector3 = -player.camera.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var pos: Vector3 = player.global_position + fwd * 2.0
	pos.y = 0.0
	var t = TripwireScript.new()
	t.position = pos
	t.rotation.y = atan2(fwd.x, fwd.z)   # проволока перпендикулярна взгляду
	add_child(t)
	_refresh_hud_counts()


## resume — продолжить с сохранённой главы. В сети сюжет всегда с начала и без вступления
## (вступление ставит игру на паузу, а в сети мир не останавливается).
func _start_game(resume: bool = false) -> void:
	started = true
	music.enabled = true
	main_menu.hide_menu()
	var save: Dictionary = StoryScript.load_save()
	if net.connected:
		_begin_story()
	elif resume and int(save["stage"]) > 0:
		_begin_story(save["stage"], save["pages"])
	else:
		StoryScript.write_save(0, 0)
		_show_game_ui(false)
		story_ui.play_intro()


func _begin_story(from_stage: int = 0, found_pages: int = 0) -> void:
	if from_stage > 0:
		player.global_position = story.start_point(from_stage)
		day_night.time_of_day = CHAPTER_HOURS[from_stage]
		last_hour = CHAPTER_HOURS[from_stage]
	player.camera.current = true
	_show_game_ui(true)
	story_ui.set_shown(true)
	story.start(from_stage, found_pages)
	var goal = story.target() if from_stage > 0 else null
	if goal != null:
		var to: Vector3 = goal - player.global_position
		player.rotation.y = atan2(-to.x, -to.z)   # лицом к цели
	if unlock_msg != "":
		_flash(unlock_msg)
	get_tree().paused = false


## Качество, чувствительность и громкость берутся из настроек; меняются сразу.
func _apply_settings() -> void:
	SettingsScript.apply_graphics(get_viewport(), day_night.sun)
	city.apply_quality(SettingsScript.quality)
	SettingsScript.apply_audio()
	player.look_sens = SettingsScript.look_sensitivity()


func _close_menu() -> void:
	story_ui.close_journal()
	Input.emulate_mouse_from_touch = false
	menu_layer.visible = false
	get_tree().paused = false


func _restart() -> void:
	_close_menu()
	net.close()
	get_tree().reload_current_scene()


# ---------- сеть: игра на двоих ----------

## Пауза только в одиночной игре: в сети мир не останавливается, иначе второй игрок будет стоять.
func _set_paused(on: bool) -> void:
	get_tree().paused = on and not net.connected


func _on_play() -> void:
	if net.role == Netlink.ROLE_CLIENT:
		return   # у клиента кнопка выключена: ждём хоста
	if net.role == Netlink.ROLE_HOST:
		if not net.connected:
			main_menu.set_net_status("Сначала дождитесь напарника")
			return
		net.send_start()
	_start_game()


func _on_continue() -> void:
	if net.role == Netlink.ROLE_CLIENT or net.role == Netlink.ROLE_HOST:
		return
	_start_game(true)


func _on_net_status(text: String) -> void:
	main_menu.set_net_status(text)


## Хост нажал «СОЗДАТЬ ИГРУ»: ИГРАТЬ станет доступно, когда подключится напарник.
func _net_host() -> void:
	if net.host():
		main_menu.set_play_state(false, "ЖДЁМ НАПАРНИКА")


func _net_join(ip: String) -> void:
	if ip == "":
		main_menu.set_net_status("Введите адрес хоста")
		return
	if net.join(ip):
		main_menu.set_play_state(false, "ЖДЁМ ХОСТА")


## Соединение установлено (true) — у хоста появляется аватар напарника, у клиента — копия мира хоста.
func _on_net_connected(on: bool) -> void:
	if not on:
		return
	if remote == null:
		remote = RemotePlayerScript.new()
		add_child(remote)
	if net.role == Netlink.ROLE_HOST:
		spawner.targets = [player, remote]
		main_menu.set_play_state(true, "ИГРАТЬ")
		main_menu.set_net_status("Напарник подключился. Нажмите ИГРАТЬ: игра начнётся у обоих.")
	else:
		spawner.set_puppet(true)
		day_night.external_time = true
		main_menu.set_play_state(false, "ЖДЁМ ХОСТА")
		main_menu.set_net_status("Подключено к хосту. Ждём, пока он нажмёт ИГРАТЬ.")


## Связь потеряна или не установилась. В игре — конец сессии, в меню — сообщение.
func _on_net_lost(reason: String) -> void:
	net.close()
	if remote != null:
		remote.queue_free()
		remote = null
	spawner.set_puppet(false)
	day_night.external_time = false
	spawner.targets = [player]
	if started:
		_net_over(reason)
	else:
		main_menu.set_net_status(reason)
		main_menu.set_play_state(true, "ИГРАТЬ")


## Конец сессии у этого игрока: экран гибели с понятной причиной.
func _net_over(reason: String) -> void:
	if dead:
		return
	dead = true
	perks.visible = false
	music.enabled = false
	story.active = false
	story_ui.set_shown(false)
	_save_record()
	_open_menu()
	menu_title.text = reason


## Net вызывает это 10–15 раз в секунду: отправляем своё состояние.
func net_tick() -> void:
	if net.role == Netlink.ROLE_HOST:
		net.send_host_state({"snap": spawner.pack_snapshot(), "pos": player.global_position,
				"yaw": player.rotation.y, "crouch": player.crouching, "conc": player.concealed,
				"spd": _player_speed(), "tod": day_night.time_of_day, "wave": spawner.wave,
				"kills": spawner.kills, "inter": spawner.intermission, "left": spawner.to_spawn})
	elif net.role == Netlink.ROLE_CLIENT:
		net.send_client_state({"pos": player.global_position, "yaw": player.rotation.y,
				"crouch": player.crouching, "conc": player.concealed, "spd": _player_speed()})


func _player_speed() -> float:
	return Vector2(player.velocity.x, player.velocity.z).length()


## Клиент: мир хоста — зомби, время, волна, и где сейчас хост.
func net_on_host_state(d: Dictionary) -> void:
	if remote != null:
		remote.apply_net(d)
	day_night.time_of_day = d["tod"]
	spawner.apply_state(d)
	spawner.apply_snapshot(d["snap"])


## Хост: где сейчас клиент, и что он делает (прячется, идёт, стоит).
func net_on_client_state(d: Dictionary) -> void:
	if remote != null:
		remote.apply_net(d)


func net_on_hit(slot: int, amount: float, at: Vector3, head_mult: float, sender: int, source: Vector3) -> void:
	spawner.hit_from_net(slot, amount, at, head_mult, sender, source)


func net_on_boom(pos: Vector3, radius: float, dmg: float, sender: int) -> void:
	BlastScript.detonate(get_tree(), self, pos, radius, dmg, sender)


func net_on_noise(pos: Vector3, radius: float, loud: bool) -> void:
	Hearing.emit(get_tree(), pos, radius, loud)


func net_on_peer_dead() -> void:
	_net_over("НАПАРНИК ПОГИБ")


func net_on_hurt(amount: float) -> void:
	player.take_damage(amount)


func net_on_reward(points: int) -> void:
	bank += points
	_refresh_hud_counts()


func net_on_wave(number: int, bonus: int) -> void:
	bank += bonus
	_refresh_hud_counts()
	_flash("Волна %d зачищена: +%d очков" % [number, bonus])


func net_on_start() -> void:
	_start_game()


## Хост: напарник просит выпустить сюжетного зомби.
func net_on_story_spawn(kind: String, pos: Vector3) -> void:
	spawner.spawn_story(kind, pos)


func net_on_airdrop(pos: Vector3) -> void:
	_place_airdrop(pos)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and menu_layer != null:
		_open_menu()
