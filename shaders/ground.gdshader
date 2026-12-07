shader_type spatial;

// Dalles de pierre usées : relief (joints creusés, dalles inclinées, fissures),
// plaques de mousse et flaques d'eau qui reflètent la lumière. Coordonnées monde.
uniform vec3 stone_a : source_color = vec3(0.17, 0.16, 0.15);
uniform vec3 stone_b : source_color = vec3(0.27, 0.25, 0.23);
uniform vec3 moss : source_color = vec3(0.12, 0.15, 0.09);
uniform vec3 grout : source_color = vec3(0.04, 0.04, 0.035);
uniform float tile_size = 1.8;
uniform float bump_strength = 1.0;
uniform float puddle_amount : hint_range(0.0, 1.0) = 0.5;

varying vec3 world_pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

// Hauteur du sol (en mètres) et masques utiles au point xz.
float ground_height(vec2 xz, out float stone_mask, out vec2 cell, out float puddle, out float cracks) {
	vec2 p = xz / tile_size;
	p.x += mod(floor(p.y), 2.0) * 0.5; // rangées décalées
	cell = floor(p);
	vec2 f = fract(p);
	float edge = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
	float wobble = (fbm(xz * 2.5) - 0.5) * 0.06;
	stone_mask = smoothstep(0.02, 0.08, edge + wobble);
	// Chaque dalle est légèrement penchée.
	float tilt = (hash(cell + 3.1) - 0.5) * 0.05 * (f.x - 0.5) + (hash(cell + 7.7) - 0.5) * 0.05 * (f.y - 0.5);
	cracks = smoothstep(0.0, 0.025, abs(fbm(xz * 0.9 + 4.0) - 0.5));
	float h = stone_mask * (0.035 + tilt + fbm(xz * 7.0) * 0.012) - (1.0 - cracks) * 0.012;
	puddle = smoothstep(0.62, 0.66, fbm(xz * 0.11 + 30.0) + (puddle_amount - 0.5) * 0.2);
	return mix(h, 0.02, puddle); // l'eau remplit les creux : surface plate
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float sm;
	float pd;
	float cr;
	vec2 cell;
	float h = ground_height(world_pos.xz, sm, cell, pd, cr);

	// Normale tirée du relief (différences finies).
	float e = 0.015;
	float d0; float d1; float d2; vec2 c0;
	float hx = ground_height(world_pos.xz + vec2(e, 0.0), d0, c0, d1, d2);
	float hz = ground_height(world_pos.xz + vec2(0.0, e), d0, c0, d1, d2);
	vec3 n = normalize(vec3(-(hx - h) / e * bump_strength, 1.0, -(hz - h) / e * bump_strength));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	float hc = hash(cell);
	float detail = fbm(world_pos.xz * 1.7 + hc * 13.0);
	vec3 stone = mix(stone_a, stone_b, hc) * (0.75 + 0.5 * detail);
	stone *= 1.0 - 0.4 * (1.0 - cr);
	float moss_mask = smoothstep(0.52, 0.78, fbm(world_pos.xz * 0.25 + 10.0));
	stone = mix(stone, moss * (0.8 + 0.4 * detail), moss_mask * 0.75);
	vec3 joint = mix(grout, moss * 0.5, moss_mask);
	vec3 albedo = mix(joint, stone, sm);
	float rough = mix(1.0, 0.8 + 0.12 * hc, sm);

	// Flaques : sombres et lisses, elles reflètent braseros et lune.
	albedo = mix(albedo, albedo * 0.3 + vec3(0.008, 0.01, 0.014), pd);
	ALBEDO = albedo;
	ROUGHNESS = mix(rough, 0.03, pd);
	SPECULAR = mix(0.3, 0.6, pd);
}
