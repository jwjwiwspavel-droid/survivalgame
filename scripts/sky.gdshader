shader_type sky;
// Небо игры: градиент, солнце, закат, облака, луна и звёзды.
// Всё считается на лету, внешних картинок нет. Облака берут шум из текстуры,
// которую игра создаёт сама при запуске (дёшево для телефона).

uniform vec3 top_color : source_color = vec3(0.23, 0.46, 0.82);
uniform vec3 horizon_color : source_color = vec3(0.66, 0.77, 0.9);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.85);
uniform vec3 cloud_lit : source_color = vec3(1.0, 0.98, 0.95);
uniform vec3 cloud_dark : source_color = vec3(0.55, 0.62, 0.74);
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 moon_dir = vec3(0.0, -1.0, 0.0);
uniform float golden = 0.0;
uniform float night = 0.0;
uniform float cover = 0.42;
uniform float clouds_on = 1.0;
uniform vec2 drift = vec2(0.0);
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float up = max(d.y, 0.0);
	vec3 col = mix(horizon_color, top_color, pow(up, 0.55));

	vec3 s = normalize(sun_dir);
	float sd = max(dot(d, s), 0.0);
	// зарево вокруг солнца, на закате широкое и тёплое
	float low = 1.0 - smoothstep(0.0, 0.45, up);
	col += sun_color * (pow(sd, 6.0) * (0.10 + 0.55 * golden * low) + pow(sd, 60.0) * 0.35) * (1.0 - night);
	float disc = smoothstep(0.99925, 0.99955, sd) * step(-0.02, d.y);
	col = mix(col, sun_color * 1.6, disc * (1.0 - night));

	float clear = 1.0;
	if (clouds_on > 0.5 && d.y > 0.0) {
		vec2 uv = d.xz / (d.y + 0.16) * 0.16 + drift;
		float n = texture(noise_tex, uv).r * 0.72 + texture(noise_tex, uv * 3.1 + drift * 1.7).r * 0.28;
		float c = smoothstep(1.0 - cover, 1.0 - cover + 0.22, n);
		c *= smoothstep(0.0, 0.14, d.y);
		// край облака светлее середины, со стороны солнца добавляется отблеск
		float thick = smoothstep(1.0 - cover + 0.05, 1.0 - cover + 0.38, n);
		vec3 cc = mix(cloud_lit, cloud_dark, thick * 0.8);
		cc += sun_color * pow(sd, 8.0) * (1.0 - thick) * 0.5 * (1.0 - night);
		col = mix(col, cc, c * 0.92);
		clear = 1.0 - c;
	}

	if (night > 0.01) {
		vec3 p = d * 70.0;
		vec3 cell = floor(p);
		float r = hash13(cell);
		if (r > 0.86) {
			vec3 off = vec3(hash13(cell + 1.7), hash13(cell + 4.3), hash13(cell + 9.1));
			float dist = length(p - cell - 0.5 - (off - 0.5) * 0.6);
			float star = smoothstep(0.17, 0.04, dist) * (0.3 + 0.7 * hash13(cell + 2.9));
			col += vec3(0.8, 0.86, 1.0) * star * night * clear * smoothstep(0.0, 0.2, d.y);
		}
		vec3 m = normalize(moon_dir);
		float md = dot(d, m);
		float moon = smoothstep(0.99915, 0.99935, md);
		float crater = 1.0;
		if (moon > 0.0) {
			vec3 q = (d - m) * 160.0;
			crater = 0.72 + 0.28 * smoothstep(0.35, 0.65, texture(noise_tex, q.xy * 0.11 + q.z * 0.07).r);
		}
		col = mix(col, vec3(0.86, 0.89, 0.97) * crater, moon * night * (0.25 + 0.75 * clear));
		col += vec3(0.25, 0.32, 0.55) * pow(max(md, 0.0), 180.0) * night * 0.55;
	}

	// ниже горизонта — цвет дымки, чтобы не было шва с туманом
	col = mix(col, horizon_color * 0.75, smoothstep(0.0, 0.18, -d.y));
	COLOR = col;
}
