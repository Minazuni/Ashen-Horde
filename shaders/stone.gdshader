shader_type spatial;

// Pierre de taille vieillie pour les ruines : triplanaire en coordonnées monde,
// avec relief (bosses et éclats) et mousse sur le bas et les dessus.
uniform vec3 base_color : source_color = vec3(0.26, 0.25, 0.24);
uniform vec3 dark_color : source_color = vec3(0.1, 0.1, 0.095);
uniform vec3 moss : source_color = vec3(0.12, 0.15, 0.09);
uniform float bump_strength = 0.06;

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
		p *= 2.1;
		a *= 0.5;
	}
	return v;
}

float tri(vec3 p, vec3 w) {
	return fbm(p.yz * 2.0) * w.x + fbm(p.xz * 2.0) * w.y + fbm(p.xy * 2.0) * w.z;
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 w = abs(world_normal);
	w /= (w.x + w.y + w.z);
	float n = tri(world_pos, w);

	// Relief : gradient du bruit, retiré de la normale.
	float e = 0.02;
	vec3 grad = vec3(tri(world_pos + vec3(e, 0, 0), w) - n,
			tri(world_pos + vec3(0, e, 0), w) - n,
			tri(world_pos + vec3(0, 0, e), w) - n) / e;
	grad -= dot(grad, world_normal) * world_normal;
	vec3 bumped = normalize(world_normal - grad * bump_strength);
	NORMAL = normalize((VIEW_MATRIX * vec4(bumped, 0.0)).xyz);

	vec3 col = mix(dark_color, base_color, smoothstep(0.2, 0.75, n));
	float moss_mask = smoothstep(0.55, 0.85, fbm(world_pos.xz * 0.8 + world_pos.y)) * (w.y + smoothstep(1.2, 0.0, world_pos.y));
	col = mix(col, moss, clamp(moss_mask, 0.0, 0.8));
	ALBEDO = col;
	ROUGHNESS = 0.92;
	SPECULAR = 0.3;
}
