shader_type spatial;
// Morts-vivants animés sur le GPU (voir scripts/autoload/vat.gd et enemy_renderer.gd).
// La pose de chaque sommet est lue dans une texture : une ligne par image de
// l'animation, une colonne par sommet. Par instance (INSTANCE_CUSTOM) :
//   x, y : lignes des deux images encadrant l'instant ; z : mélange entre les deux ;
//   w : éclat blanc quand l'ennemi est touché.
// Le reste reprend l'habillage de dark_model.gdshader (ternir, crasse).

uniform sampler2D vat_pos : filter_nearest;
uniform sampler2D vat_nrm : filter_nearest;
// Première colonne de cette surface (les yeux suivent le corps dans la texture).
uniform int vertex_offset = 0;
// Yeux : couleur émissive pure, sans texture.
uniform bool eyes = false;
uniform vec4 eye_color : source_color = vec4(1.0, 0.15, 0.05, 1.0);

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float desaturate : hint_range(0.0, 1.0) = 0.75;
uniform float darken : hint_range(0.0, 2.0) = 0.72;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.95;
uniform float grime : hint_range(0.0, 1.0) = 0.5;
// Liseré lumineux sur les bords de la silhouette (rim light), pour détacher la horde
// d'un sol de même couleur. rgb : couleur, a : intensité (0 = aucun).
uniform vec4 rim_color : source_color = vec4(1.0, 0.7, 0.35, 0.0);
uniform float rim_power = 3.0;

varying vec3 world_pos;
varying float flash;

void vertex() {
	int id = VERTEX_ID + vertex_offset;
	int ra = int(INSTANCE_CUSTOM.x + 0.5);
	int rb = int(INSTANCE_CUSTOM.y + 0.5);
	float t = INSTANCE_CUSTOM.z;
	vec3 pa = texelFetch(vat_pos, ivec2(id, ra), 0).xyz;
	vec3 pb = texelFetch(vat_pos, ivec2(id, rb), 0).xyz;
	vec3 na = texelFetch(vat_nrm, ivec2(id, ra), 0).xyz;
	vec3 nb = texelFetch(vat_nrm, ivec2(id, rb), 0).xyz;
	VERTEX = mix(pa, pb, t);
	NORMAL = normalize(mix(na, nb, t));
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	flash = INSTANCE_CUSTOM.w;
}

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i + vec3(0, 0, 0)), hash(i + vec3(1, 0, 0)), f.x),
				mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
				mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void fragment() {
	if (eyes) {
		ALBEDO = eye_color.rgb;
		EMISSION = eye_color.rgb * 7.0;
	} else {
		vec3 c = texture(albedo_tex, UV).rgb;
		float luma = dot(c, vec3(0.299, 0.587, 0.114));
		c = mix(c, vec3(luma), desaturate) * darken * tint.rgb;
		float n = noise(world_pos * 2.7) * 0.6 + noise(world_pos * 9.0) * 0.4;
		float low = clamp(1.0 - world_pos.y * 0.5, 0.0, 1.0);
		c *= mix(1.0, 0.55 + 0.45 * n, grime * (0.6 + 0.4 * low));
		ALBEDO = mix(c, vec3(1.0), flash * 0.75);
		ROUGHNESS = clamp(roughness_value + (n - 0.5) * 0.2, 0.0, 1.0);
		EMISSION = vec3(flash * 0.6);
		EMISSION += rim_color.rgb * rim_color.a * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
	}
}
