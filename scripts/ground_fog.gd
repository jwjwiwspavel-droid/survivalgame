extends Node3D
## Утренний туман у земли: полупрозрачная пелена на высоте пояса.
## Ноги зомби и колёса машин тонут в ней, а сами зомби поднимаются из неё.
## Не строится на НИЗКОМ качестве: там остаётся только общий туман сцены.

const SettingsScript := preload("res://scripts/settings.gd")
const HEIGHT := 0.9
const SIZE := 170.0
const FOG_SHADER := """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
uniform float amount = 0.0;
uniform vec3 fog_color : source_color = vec3(0.82, 0.84, 0.86);
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float edge = 1.0 - smoothstep(0.55, 1.0, max(abs(c.x), abs(c.y)));
	vec2 p = wpos.xz * 0.14;
	float n = 0.5 + 0.25 * sin(p.x * 2.1 + TIME * 0.2 + sin(p.y * 1.7))
		+ 0.25 * sin(p.y * 2.7 - TIME * 0.15 + cos(p.x * 1.3));
	ALBEDO = fog_color;
	ALPHA = amount * edge * (0.1 + 0.34 * n);
}
"""

var follow: Node3D
var amount := 0.0        # 0..1: сила тумана, задаёт day_night.morning
var enabled := true
var _mesh: MeshInstance3D
var _mat: ShaderMaterial
var _quality_seen := -1


func _ready() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(SIZE, SIZE)
	var shader := Shader.new()
	shader.code = FOG_SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = shader
	_mesh = MeshInstance3D.new()
	_mesh.mesh = plane
	_mesh.material_override = _mat
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)


func _process(_delta: float) -> void:
	_check_quality()
	if follow != null:
		# пелена всегда вокруг игрока, но на одной высоте
		global_position = Vector3(follow.global_position.x, HEIGHT, follow.global_position.z)
	_mesh.visible = enabled and amount > 0.01
	_mat.set_shader_parameter("amount", amount)


## Цвет пелены: днём белёсая, ночью тёмно-синяя.
func tint(color: Color) -> void:
	_mat.set_shader_parameter("fog_color", color)


func _check_quality() -> void:
	var q: int = SettingsScript.quality
	if q == _quality_seen:
		return
	_quality_seen = q
	enabled = q >= 1
