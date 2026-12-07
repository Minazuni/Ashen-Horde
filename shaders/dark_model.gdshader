shader_type spatial;
// Habillage « dark fantasy » des modèles KayKit (colorés à l'origine) :
// couleurs ternies et assombries, teinte, crasse irrégulière, liseré lumineux
// optionnel (spectres, gardiens) et zones émissives (yeux).

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float desaturate : hint_range(0.0, 1.0) = 0.55;
uniform float darken : hint_range(0.0, 2.0) = 0.8;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.85;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.0;
uniform float grime : hint_range(0.0, 1.0) = 0.35;
uniform vec4 rim_color : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 0.0);
uniform float emission_energy = 4.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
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
	vec3 c = texture(albedo_tex, UV).rgb;
	float luma = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(luma), desaturate) * darken * tint.rgb;
	// Crasse : taches sombres à deux échelles, plus marquées vers le bas.
	float n = noise(world_pos * 2.7) * 0.6 + noise(world_pos * 9.0) * 0.4;
	float low = clamp(1.0 - world_pos.y * 0.5, 0.0, 1.0);
	c *= mix(1.0, 0.55 + 0.45 * n, grime * (0.6 + 0.4 * low));
	ALBEDO = c;
	ROUGHNESS = clamp(roughness_value + (n - 0.5) * 0.2, 0.0, 1.0);
	METALLIC = metallic_value;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = emission_color.rgb * emission_color.a * emission_energy + rim_color.rgb * rim * rim_color.a * 2.0;
}
