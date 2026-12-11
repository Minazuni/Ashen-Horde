shader_type canvas_item;
// Orbe de liquide façon Diablo : un disque rempli jusqu'à `fill`, surface ondulée,
// traînée claire (`trail`) qui montre les PV perdus récemment, reflet de verre.

uniform float fill : hint_range(0.0, 1.0) = 1.0;
uniform float trail : hint_range(0.0, 1.0) = 1.0;
uniform vec4 liquid_top : source_color = vec4(0.85, 0.12, 0.08, 1.0);
uniform vec4 liquid_bottom : source_color = vec4(0.32, 0.0, 0.02, 1.0);
uniform vec4 trail_color : source_color = vec4(1.0, 0.85, 0.6, 0.55);
// 0 = calme, 1 = bouillonne (PV bas).
uniform float agitation : hint_range(0.0, 1.0) = 0.0;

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

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float edge = fwidth(r);
	float disc = 1.0 - smoothstep(1.0 - edge * 1.5, 1.0, r);
	if (disc <= 0.0) {
		discard;
	}
	// Hauteur du liquide (y vers le bas en UV) et vague de surface.
	float speed = 1.6 + agitation * 3.0;
	float amp = 0.025 + agitation * 0.03;
	float wave = sin(p.x * 5.0 + TIME * speed) * amp + sin(p.x * 9.0 - TIME * speed * 1.4) * amp * 0.5;
	float level = 1.0 - fill * 2.0;  // en coordonnées p (-1 haut, 1 bas)
	float trail_level = 1.0 - trail * 2.0;
	float h = p.y - (level + wave * step(0.001, fill) * step(fill, 0.999));
	float in_liquid = smoothstep(-0.015, 0.015, h);
	float in_trail = smoothstep(-0.015, 0.015, p.y - trail_level) * (1.0 - in_liquid);

	// Liquide : dégradé vertical, volutes lentes, assombri sur les bords (sphère).
	float swirl = noise(p * 3.0 + vec2(TIME * 0.25, -TIME * 0.4)) * 0.6
			+ noise(p * 7.0 - vec2(TIME * 0.5, TIME * 0.2)) * 0.4;
	vec3 col = mix(liquid_top.rgb, liquid_bottom.rgb, clamp(p.y * 0.5 + 0.5, 0.0, 1.0));
	col *= 0.75 + swirl * 0.5;
	// Ligne claire juste sous la surface.
	col += liquid_top.rgb * smoothstep(0.08, 0.0, h) * in_liquid * 0.8;
	float shade = 1.0 - pow(r, 3.0) * 0.65;

	vec3 empty = vec3(0.025, 0.02, 0.02) + vec3(0.03) * (1.0 - r);
	vec3 base = mix(empty, col * shade, in_liquid);
	base = mix(base, trail_color.rgb * 0.6, in_trail * trail_color.a);

	// Reflet de verre en haut à gauche et liseré sombre au bord.
	float spec = smoothstep(0.35, 0.0, length(p - vec2(-0.35, -0.45)) - 0.12) * 0.35;
	float rim = smoothstep(0.8, 1.0, r) * 0.55;
	base = base * (1.0 - rim) + vec3(spec);
	COLOR = vec4(base, disc);
}
