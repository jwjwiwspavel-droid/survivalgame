extends Node3D
## Смена дня и ночи: солнце, луна, цвет неба, туман.

const GroundFogScript := preload("res://scripts/ground_fog.gd")

# реальное время: день с 5:30 до 19:30 идёт 3 минуты, ночь — 2 минуты
@export var day_seconds := 180.0
@export var night_seconds := 120.0
var time_of_day := 8.0                    # игровые часы 0..24
var external_time := false                # в сети на клиенте время присылает хост

var sun: DirectionalLight3D
var moon: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial

const SKY_DAY_TOP := Color(0.25, 0.5, 0.85)
const SKY_DAY_HOR := Color(0.7, 0.8, 0.9)
const SKY_NIGHT_TOP := Color(0.01, 0.02, 0.06)
const SKY_NIGHT_HOR := Color(0.04, 0.05, 0.1)
const SKY_DUSK_HOR := Color(0.95, 0.5, 0.25)

# звёзды и луна рисуются на сфере вокруг камеры; ночью видны, днём гаснут
const STAR_SHADER := """shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never, fog_disabled;
uniform float night_amount = 0.0;
uniform vec3 moon_dir = vec3(0.0, 1.0, 0.0);
varying vec3 dir;
float hash(vec3 p) {
	return fract(sin(dot(p, vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}
void vertex() {
	dir = VERTEX;
}
void fragment() {
	vec3 d = normalize(dir);
	float up = smoothstep(-0.02, 0.12, d.y);
	vec3 cell = floor(d * 160.0);
	float r = hash(cell);
	float star = step(0.994, r) * (0.35 + 0.65 * hash(cell + vec3(3.1, 7.7, 1.3)));
	float twinkle = 0.8 + 0.2 * sin(TIME * (2.0 + 6.0 * r));
	float moon = smoothstep(0.9982, 0.9990, dot(d, normalize(moon_dir)));
	vec3 col = vec3(0.85, 0.9, 1.0) * star * twinkle + vec3(0.9, 0.92, 1.0) * moon;
	ALBEDO = col * up * night_amount;
}
"""
var stars: MeshInstance3D
var star_mat: ShaderMaterial
var follow: Node3D
var storm := 0.0   # 0..1: дождь затягивает небо и туман (ставит weather.gd)
var morning := 0.0 # 0..1: утренний туман у земли, максимум около 6:00
var ground   # утренний туман у земли (ground_fog.gd)

func _ready() -> void:
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)

	moon = DirectionalLight3D.new()
	moon.light_color = Color(0.5, 0.6, 0.9)
	moon.light_energy = 0.0
	add_child(moon)

	sky_mat = ProceduralSkyMaterial.new()
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.fog_enabled = true
	env.fog_density = 0.01
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	env.adjustment_saturation = 1.14
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sphere := SphereMesh.new()
	sphere.radius = 190.0
	sphere.height = 380.0
	sphere.radial_segments = 24
	sphere.rings = 12
	var shader := Shader.new()
	shader.code = STAR_SHADER
	star_mat = ShaderMaterial.new()
	star_mat.shader = shader
	stars = MeshInstance3D.new()
	stars.mesh = sphere
	stars.material_override = star_mat
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(stars)

	ground = GroundFogScript.new()
	add_child(ground)
	_apply()

func _process(delta: float) -> void:
	if not external_time:
		var rate := (10.0 / night_seconds) if is_night() else (14.0 / day_seconds)
		time_of_day = fposmod(time_of_day + delta * rate, 24.0)
	if follow != null:
		stars.global_position = follow.global_position
	ground.follow = follow
	_apply()

func is_night() -> bool:
	return time_of_day < 5.5 or time_of_day > 19.5

func get_time_string() -> String:
	var h := int(time_of_day)
	var m := int((time_of_day - h) * 60.0)
	return "%02d:%02d" % [h, m]

func _apply() -> void:
	# угол солнца: 6:00 восход, 12:00 зенит, 18:00 закат
	var a := (time_of_day / 24.0) * TAU - PI * 0.5
	sun.rotation = Vector3(-sin(a) * 1.2, 0.6, 0.0)
	moon.rotation = Vector3(sin(a) * 1.2, 0.6 + PI, 0.0)
	var h := sin(a)  # высота солнца: >0 день
	var day: float = clampf(h * 2.5 + 0.2, 0.0, 1.0)
	var dusk: float = clampf(1.0 - absf(h) * 4.0, 0.0, 1.0)
	# утренний туман: с 4:00 нарастает, к 6:30 максимум, к 9:00 гаснет
	morning = clampf(1.0 - absf(time_of_day - 6.5) / 2.5, 0.0, 1.0)
	ground.amount = morning

	sun.light_energy = day * 1.2 * (1.0 - 0.5 * storm)
	sun.visible = day > 0.02
	moon.light_energy = (1.0 - day) * 0.15
	moon.visible = day < 0.98

	# дождь: небо серое, туман гуще, звёзды закрыты облаками
	var gray := Color(0.28, 0.3, 0.33)
	sky_mat.sky_top_color = SKY_NIGHT_TOP.lerp(SKY_DAY_TOP, day).lerp(gray.darkened(0.3), storm * 0.6)
	var hor := SKY_NIGHT_HOR.lerp(SKY_DAY_HOR, day).lerp(gray, storm * 0.5)
	sky_mat.sky_horizon_color = hor.lerp(SKY_DUSK_HOR, dusk * 0.6 * (1.0 - storm))
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
	sky_mat.ground_bottom_color = sky_mat.sky_top_color.darkened(0.5)
	env.fog_light_color = sky_mat.sky_horizon_color.lerp(Color(0.86, 0.87, 0.89), morning * 0.5)
	env.fog_density = lerp(0.03, 0.01, day) + storm * 0.02 + morning * 0.035
	env.ambient_light_energy = lerp(0.25, 1.0, day) * (1.0 - 0.3 * storm)
	star_mat.set_shader_parameter("night_amount", (1.0 - day) * (1.0 - 0.8 * storm))
	star_mat.set_shader_parameter("moon_dir", moon.global_transform.basis.z)
