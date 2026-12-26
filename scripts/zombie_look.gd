extends RefCounted
## Общий материал тел зомби: цвет из вершин, контурная подсветка (силуэт читается
## в сумерках и ночью) и короткая вспышка при попадании.

const CODE := """shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform vec3 rim_color : source_color = vec3(0.5, 0.6, 0.9);
uniform float rim_strength = 0.1;
instance uniform float flash = 0.0;
void fragment() {
	vec3 c = COLOR.rgb;
	if (!OUTPUT_IS_SRGB) {
		c = mix(pow((c + vec3(0.055)) / 1.055, vec3(2.4)), c / 12.92, vec3(lessThan(c, vec3(0.04045))));
	}
	ALBEDO = c;
	ROUGHNESS = 0.82;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = rim_color * rim * rim_strength + vec3(0.55, 0.12, 0.08) * flash * (0.35 + rim);
}
"""

static var _mat: ShaderMaterial


static func material() -> ShaderMaterial:
	if _mat == null:
		var shader := Shader.new()
		shader.code = CODE
		_mat = ShaderMaterial.new()
		_mat.shader = shader
	return _mat


## Вызывает day_night: ночью контур холодный лунный, на закате тёплый.
static func set_light(darkness: float, golden: float, sun_color: Color) -> void:
	var m := material()
	var col := Color(1.0, 0.95, 0.88).lerp(sun_color, golden).lerp(Color(0.35, 0.48, 0.9), darkness)
	m.set_shader_parameter("rim_color", col)
	m.set_shader_parameter("rim_strength", 0.12 + 0.22 * golden + 0.1 * darkness)
