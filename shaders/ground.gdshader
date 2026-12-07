shader_type spatial;

// Sol des cartes, en coordonnées monde, posé sur le relief (terrain.gd) :
// - dalles de pierre usées (joints, fissures, mousse) par plaques (tile_amount) ;
// - ailleurs, terre ou sable (earth), avec des rides de dunes (ripple) ;
// - roche nue sur les pentes raides (rock_color) ;
// - flaques qui reflètent la lumière (gelées sous la neige) ;
// - neige (snow_amount) sur le plat, et fissures lumineuses (lave, veines : glow_*).
uniform vec3 stone_a : source_color = vec3(0.17, 0.16, 0.15);
uniform vec3 stone_b : source_color = vec3(0.27, 0.25, 0.23);
uniform vec3 moss : source_color = vec3(0.12, 0.15, 0.09);
uniform vec3 grout : source_color = vec3(0.04, 0.04, 0.035);
uniform vec3 earth : source_color = vec3(0.1, 0.09, 0.08);
uniform vec3 rock_color : source_color = vec3(0.2, 0.19, 0.18);
uniform vec3 snow_color : source_color = vec3(0.86, 0.9, 0.97);
uniform vec3 glow_color : source_color = vec3(1.0, 0.35, 0.08);
uniform float tile_size = 1.8;
uniform float bump_strength = 1.0;
uniform float puddle_amount : hint_range(0.0, 1.0) = 0.5;
uniform float tile_amount : hint_range(0.0, 1.0) = 0.6;
uniform float snow_amount : hint_range(0.0, 1.0) = 0.0;
uniform float glow_amount : hint_range(0.0, 4.0) = 0.0;
uniform float ripple : hint_range(0.0, 1.0) = 0.0;

varying vec3 world_pos;
varying vec3 world_normal;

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
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

// Part du sol dallée en ce point (plaques irrégulières).
float paved(vec2 xz) {
	return smoothstep(0.47, 0.53, fbm(xz * 0.035 + 7.0) + (tile_amount - 0.5) * 0.7);
}

// Relief fin (m) et masques au point xz.
float ground_height(vec2 xz, float pave, out float stone_mask, out vec2 cell, out float puddle, out float cracks) {
	vec2 p = xz / tile_size;
	p.x += mod(floor(p.y), 2.0) * 0.5; // rangées décalées
	cell = floor(p);
	vec2 f = fract(p);
	float edge = min(min(f.x, 1.0 - f.x), min(f.y, 1.0 - f.y));
	float wobble = (fbm(xz * 2.5) - 0.5) * 0.06;
	stone_mask = smoothstep(0.02, 0.08, edge + wobble) * pave;
	float tilt = (hash(cell + 3.1) - 0.5) * 0.05 * (f.x - 0.5) + (hash(cell + 7.7) - 0.5) * 0.05 * (f.y - 0.5);
	cracks = smoothstep(0.0, 0.025, abs(fbm(xz * 0.9 + 4.0) - 0.5));
	float tiles = stone_mask * (0.035 + tilt + fbm(xz * 7.0) * 0.012);
	// Terre : mottes, et rides de sable perpendiculaires au vent.
	float dirt = fbm(xz * 3.0) * 0.03 + ripple * sin(xz.x * 3.1 + xz.y * 1.3 + fbm(xz * 0.5) * 6.0) * 0.02;
	float h = mix(dirt, tiles, pave) - (1.0 - cracks) * 0.012;
	puddle = smoothstep(0.62, 0.66, fbm(xz * 0.11 + 30.0) + (puddle_amount - 0.5) * 0.2);
	return mix(h, 0.02, puddle); // l'eau remplit les creux : surface plate
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec2 xz = world_pos.xz;
	float pave = paved(xz);
	float sm;
	float pd;
	float cr;
	vec2 cell;
	float h = ground_height(xz, pave, sm, cell, pd, cr);

	// Normale : celle du relief, plus le détail fin (différences finies).
	float e = 0.015;
	float d0; float d1; float d2; vec2 c0;
	float hx = ground_height(xz + vec2(e, 0.0), pave, d0, c0, d1, d2);
	float hz = ground_height(xz + vec2(0.0, e), pave, d0, c0, d1, d2);
	vec3 wn = normalize(world_normal);
	float slope = 1.0 - wn.y;
	vec3 n = normalize(wn + vec3(-(hx - h) / e * bump_strength, 0.0, -(hz - h) / e * bump_strength));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);

	float hc = hash(cell);
	float detail = fbm(xz * 1.7 + hc * 13.0);
	vec3 stone = mix(stone_a, stone_b, hc) * (0.75 + 0.5 * detail);
	stone *= 1.0 - 0.4 * (1.0 - cr);
	float moss_mask = smoothstep(0.52, 0.78, fbm(xz * 0.25 + 10.0));
	stone = mix(stone, moss * (0.8 + 0.4 * detail), moss_mask * 0.75);
	vec3 joint = mix(grout, moss * 0.5, moss_mask);
	vec3 tiles = mix(joint, stone, sm);
	vec3 dirt = earth * (0.7 + 0.6 * fbm(xz * 0.9 + 3.0)) * (1.0 - 0.3 * (1.0 - cr));
	dirt = mix(dirt, moss * (0.8 + 0.4 * detail), moss_mask * 0.4 * (1.0 - ripple));
	vec3 albedo = mix(dirt, tiles, pave);
	float rough = mix(1.0, mix(1.0, 0.8 + 0.12 * hc, sm), pave);

	// Pentes raides : roche nue, en strates.
	float rock = smoothstep(0.12, 0.3, slope + (fbm(xz * 0.4) - 0.5) * 0.15);
	vec3 strata = rock_color * (0.7 + 0.5 * fbm(vec2(xz.x * 0.3, world_pos.y * 3.0)));
	albedo = mix(albedo, strata, rock);
	pd *= 1.0 - rock;

	// Flaques : sombres et lisses, elles reflètent braseros et lune.
	albedo = mix(albedo, albedo * 0.3 + vec3(0.008, 0.01, 0.014), pd);
	float r_out = mix(rough, 0.03, pd);
	float spec = mix(0.3, 0.6, pd);

	// Fissures lumineuses : lave, veines de l'abîme… (dans les joints et les failles).
	vec3 emit = vec3(0.0);
	if (glow_amount > 0.0) {
		float vein = 1.0 - smoothstep(0.0, 0.012, abs(fbm(xz * 0.22 + 11.0) - 0.5));
		float crack = 1.0 - smoothstep(0.0, 0.006, abs(fbm(xz * 0.9 + 4.0) - 0.5));
		float crack_glow = max(crack, vein) * (1.0 - pd);
		float pulse = 0.75 + 0.25 * sin(TIME * 1.6 + fbm(xz * 0.3) * 9.0);
		emit = glow_color * crack_glow * glow_amount * pulse;
		albedo = mix(albedo, albedo * 0.5, crack_glow);
	}

	// Neige : sur le plat d'abord ; les flaques deviennent de la glace.
	if (snow_amount > 0.0) {
		float cover = fbm(xz * 0.3 + 21.0) * 0.5 + snow_amount * 1.1 - 0.2 - slope * 1.4;
		float snow = smoothstep(0.15, 0.3, cover);
		vec3 sn = snow_color * (0.88 + 0.12 * fbm(xz * 4.0));
		float sparkle = step(0.985, hash(floor(xz * 40.0))) * 0.6;
		albedo = mix(albedo, sn + sparkle, snow * (1.0 - pd));
		albedo = mix(albedo, vec3(0.55, 0.68, 0.78), pd * snow_amount);
		r_out = mix(r_out, 0.6, snow * (1.0 - pd));
		r_out = mix(r_out, 0.08, pd * snow_amount);
		emit *= 1.0 - snow;
	}

	ALBEDO = albedo;
	ROUGHNESS = r_out;
	SPECULAR = spec;
	EMISSION = emit;
}
