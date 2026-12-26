extends Node3D
## Смена дня и ночи: солнце, луна, небо, туман и общий свет.

const GroundFogScript := preload("res://scripts/ground_fog.gd")
const SettingsScript := preload("res://scripts/settings.gd")
const SkyShader := preload("res://scripts/sky.gdshader")
const ZombieLook := preload("res://scripts/zombie_look.gd")

const SUNRISE := 5.25
const SUNSET := 19.75

# реальное время: день с 5:30 до 19:30 идёт 3 минуты, ночь — 2 минуты
@export var day_seconds := 180.0
@export var night_seconds := 120.0
var time_of_day := 8.0                    # игровые часы 0..24
var external_time := false                # в сети на клиенте время присылает хост

var sun: DirectionalLight3D
var moon: DirectionalLight3D  # ночью лунный свет, днём мягкая голубая подсветка теней
var env: Environment
var sky_mat: ShaderMaterial
var follow: Node3D
var storm := 0.0   # 0..1: дождь затягивает небо и туман (ставит weather.gd)
var morning := 0.0 # 0..1: утренний туман у земли, максимум около 6:00
var ground   # утренний туман у земли (ground_fog.gd)

var _darkness := 0.0
var _drift := Vector2.ZERO
var _quality_seen := -1

func _ready() -> void:
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)

	moon = DirectionalLight3D.new()
	add_child(moon)

	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.014
	noise.fractal_octaves = 4
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = noise

	sky_mat = ShaderMaterial.new()
	sky_mat.shader = SkyShader
	sky_mat.set_shader_parameter("noise_tex", tex)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	# общий свет задаём цветом: телефону не надо каждый кадр пересчитывать небо в кубическую карту
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = true
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.12
	env.glow_intensity = 0.7
	env.glow_bloom = 0.05
	env.glow_hdr_threshold = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	ground = GroundFogScript.new()
	add_child(ground)
	_apply()

func _process(delta: float) -> void:
	if not external_time:
		var rate := (10.0 / night_seconds) if is_night() else (14.0 / day_seconds)
		time_of_day = fposmod(time_of_day + delta * rate, 24.0)
	_drift += Vector2(0.0035, 0.0012) * delta * (1.0 + 3.0 * storm)
	ground.follow = follow
	_apply()

func is_night() -> bool:
	return time_of_day < 5.5 or time_of_day > 19.5

## 0 — светлый день, 1 — глухая ночь (для фонарей и окон).
func darkness() -> float:
	return _darkness

func get_time_string() -> String:
	var h := int(time_of_day)
	var m := int((time_of_day - h) * 60.0)
	return "%02d:%02d" % [h, m]

# высота солнца: 0 на восходе и закате, 1 в полдень, -1 в середине ночи
func _sun_height() -> float:
	var day_len := SUNSET - SUNRISE
	if time_of_day >= SUNRISE and time_of_day <= SUNSET:
		return sin((time_of_day - SUNRISE) / day_len * PI)
	return -sin(fposmod(time_of_day - SUNSET, 24.0) / (24.0 - day_len) * PI)

func _direction(azimuth: float, elevation: float) -> Vector3:
	return Vector3(cos(elevation) * sin(azimuth), sin(elevation), cos(elevation) * cos(azimuth))

func _apply() -> void:
	var h := _sun_height()
	var day: float = smoothstep(-0.12, 0.38, h)
	var golden: float = clampf(1.0 - absf(h - 0.1) / 0.32, 0.0, 1.0) * (1.0 - storm)
	_darkness = 1.0 - day
	# утренний туман: с 4:00 нарастает, к 6:30 максимум, к 9:00 гаснет
	morning = clampf(1.0 - absf(time_of_day - 6.5) / 2.5, 0.0, 1.0)
	ground.amount = morning

	# солнце идёт по небу с востока на запад
	var progress := clampf((time_of_day - SUNRISE) / (SUNSET - SUNRISE), 0.0, 1.0)
	if time_of_day > SUNSET:
		progress = 1.0
	elif time_of_day < SUNRISE:
		progress = 0.0
	var sun_dir := _direction(0.6 + (0.5 - progress) * 2.4, h * 1.1)
	var light_dir := _direction(0.6 + (0.5 - progress) * 2.4, maxf(h * 1.1, 0.14))
	sun.basis = Basis.looking_at(-light_dir, Vector3.UP)
	sun.light_color = Color(1.0, 0.95, 0.87).lerp(Color(1.0, 0.56, 0.27), golden)
	sun.light_energy = smoothstep(-0.02, 0.2, h) * 1.15 * (1.0 - 0.6 * storm)
	sun.visible = sun.light_energy > 0.02

	var night_len := 24.0 - (SUNSET - SUNRISE)
	var np := clampf(fposmod(time_of_day - SUNSET, 24.0) / night_len, 0.0, 1.0)
	var moon_dir := _direction(PI + 0.55 - np * 1.1, 0.3 + 0.4 * sin(np * PI))
	# днём этот же источник подсвечивает тени сверху холодным светом неба
	var night_k := 1.0 - smoothstep(-0.12, 0.2, h)
	var fill_dir := _direction(0.6 + PI, 1.1).slerp(moon_dir, night_k).normalized()
	moon.basis = Basis.looking_at(-fill_dir, Vector3.UP)
	moon.light_color = Color(0.62, 0.72, 0.95).lerp(Color(0.48, 0.62, 1.0), night_k)
	moon.light_energy = lerpf(0.22, 0.55, night_k) * (1.0 - 0.5 * storm)
	moon.light_specular = lerpf(0.0, 0.6, night_k)

	# дождь: небо серое, туман гуще, солнце и звёзды закрыты облаками
	var gray := Color(0.34, 0.36, 0.4).lerp(Color(0.05, 0.06, 0.08), _darkness)
	var top := Color(0.02, 0.035, 0.095).lerp(Color(0.21, 0.43, 0.8), day)
	top = top.lerp(Color(0.24, 0.28, 0.52), golden * 0.8).lerp(gray.darkened(0.15), storm * 0.85)
	var hor := Color(0.075, 0.1, 0.19).lerp(Color(0.64, 0.75, 0.88), day)
	hor = hor.lerp(Color(0.95, 0.52, 0.29), golden * 0.85).lerp(gray, storm * 0.85)
	var lit := Color(0.13, 0.16, 0.27).lerp(Color(0.97, 0.97, 0.98), day)
	lit = lit.lerp(Color(1.0, 0.68, 0.45), golden).lerp(gray.lightened(0.1), storm)
	var dark := Color(0.035, 0.045, 0.09).lerp(Color(0.62, 0.69, 0.8), day)
	dark = dark.lerp(Color(0.45, 0.28, 0.4), golden).lerp(gray.darkened(0.35), storm)
	sky_mat.set_shader_parameter("top_color", top)
	sky_mat.set_shader_parameter("horizon_color", hor)
	sky_mat.set_shader_parameter("sun_color", sun.light_color)
	sky_mat.set_shader_parameter("cloud_lit", lit)
	sky_mat.set_shader_parameter("cloud_dark", dark)
	sky_mat.set_shader_parameter("sun_dir", sun_dir)
	sky_mat.set_shader_parameter("moon_dir", moon_dir)
	sky_mat.set_shader_parameter("golden", golden)
	sky_mat.set_shader_parameter("night", clampf(_darkness * 1.15 - 0.15, 0.0, 1.0) * (1.0 - storm))
	sky_mat.set_shader_parameter("cover", lerpf(0.42, 0.85, storm))
	sky_mat.set_shader_parameter("drift", _drift)

	env.ambient_light_color = Color(0.42, 0.52, 0.8).lerp(Color(0.63, 0.69, 0.8), day).lerp(Color(0.72, 0.55, 0.55), golden * 0.7)
	env.ambient_light_energy = lerpf(1.05, 0.72, day) * (1.0 - 0.2 * storm)

	var mist := Color(0.8, 0.82, 0.85).lerp(Color(0.2, 0.24, 0.34), _darkness)
	env.fog_light_color = hor.lerp(mist, morning * 0.45)
	env.fog_density = lerpf(0.012, 0.0045, day) + golden * 0.002 + storm * 0.018 + morning * 0.014
	env.fog_sky_affect = clampf(morning * 0.35 + storm * 0.5, 0.0, 0.6)
	ground.tint(mist)
	ZombieLook.set_light(_darkness, golden, sun.light_color)
	_check_quality()

# облака и свечение — только там, где телефон это потянет
func _check_quality() -> void:
	var q: int = SettingsScript.quality
	if q == _quality_seen:
		return
	_quality_seen = q
	sky_mat.set_shader_parameter("clouds_on", 1.0 if q >= 1 else 0.0)
	env.glow_enabled = q >= 2
