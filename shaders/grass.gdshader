shader_type spatial;
render_mode cull_disabled;

// Touffe d'herbes sèches dessinée dans un quad (découpe alpha), qui ondule au vent.
uniform vec3 base_color : source_color = vec3(0.12, 0.11, 0.06);
uniform vec3 tip_color : source_color = vec3(0.42, 0.38, 0.22);
uniform float wind_strength = 0.12;

varying float tint;

void vertex() {
	vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float h = 1.0 - UV.y; // 0 au pied, 1 en haut
	float phase = origin.x * 0.35 + origin.z * 0.27;
	float wind = sin(TIME * 1.6 + phase) * 0.7 + sin(TIME * 3.7 + phase * 2.3) * 0.3;
	VERTEX.x += wind * wind_strength * h * h;
	VERTEX.z += cos(TIME * 1.1 + phase) * wind_strength * 0.5 * h * h;
	tint = fract(sin(dot(origin.xz, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float h = 1.0 - UV.y;
	// Cinq brins effilés, de hauteurs différentes.
	float x = UV.x * 5.0;
	float blade = floor(x);
	float fx = fract(x) - 0.5;
	float blade_h = 0.55 + 0.45 * fract(sin(blade * 91.7 + tint * 13.0) * 437.5);
	float width = 0.45 * (1.0 - h / blade_h);
	float lean = (fract(sin(blade * 17.3) * 91.1) - 0.5) * h * 0.8;
	ALPHA = (abs(fx - lean) < width && h < blade_h) ? 1.0 : 0.0;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
	ALBEDO = mix(base_color, tip_color * (0.8 + 0.4 * tint), h);
	ROUGHNESS = 0.9;
	BACKLIGHT = vec3(0.25, 0.22, 0.1);
}
