shader_type spatial;
// Créatures des cartes (voir scripts/creatures.gd et enemy_renderer.gd) : un maillage
// fixe, animé ici, sans squelette. Par instance (INSTANCE_CUSTOM) :
//   x : état (0 déplacement, 1 sortie de terre, 2 chute, 3 attaque) ;
//   y : temps écoulé dans cet état ; w : éclat blanc quand la créature est touchée.
// Le modèle regarde vers +Z, pieds en y = 0.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
// Taille du modèle (m) : les amplitudes en dépendent.
uniform float height = 1.6;
// Allure : 0 pas, 1 trot (quadrupèdes, insectes), 2 vol, 3 reptation.
uniform int gait = 0;
// Cycles d'allure par seconde (le temps suit déjà la vitesse de l'ennemi).
uniform float cadence = 1.6;
uniform float desaturate : hint_range(0.0, 1.0) = 0.3;
uniform float darken : hint_range(0.0, 2.0) = 0.85;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.9;
uniform float grime : hint_range(0.0, 1.0) = 0.35;
// Liseré lumineux sur les bords de la silhouette (rim light), pour détacher la horde
// d'un sol de même couleur. rgb : couleur, a : intensité (0 = aucun).
uniform vec4 rim_color : source_color = vec4(1.0, 0.7, 0.35, 0.0);
uniform float rim_power = 3.0;

varying vec3 world_pos;
varying float flash;

// Rotation autour de l'axe X passant par les pieds (bascule avant / arrière).
vec3 pitch(vec3 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(v.x, v.y * c + v.z * s, v.z * c - v.y * s);
}

// Rotation autour de l'axe Z (roulis de la démarche).
vec3 roll(vec3 v, float a) {
	float c = cos(a);
	float s = sin(a);
	return vec3(v.x * c - v.y * s, v.x * s + v.y * c, v.z);
}

vec3 locomotion(vec3 v, float t, float h) {
	float yn = clamp(v.y / h, 0.0, 1.0);
	float ph = t * cadence * TAU;
	if (gait == 0) {
		// Pas lourd : rebond à chaque pas, roulis d'un pied sur l'autre, buste penché.
		v = roll(v, sin(ph) * 0.07 * yn);
		v.y += abs(sin(ph)) * 0.05 * h;
		v.z += 0.06 * h * yn * yn;
	} else if (gait == 1) {
		// Trot : petits bonds rapides et tangage.
		float p = ph * 1.5;
		v = pitch(v, sin(p) * 0.06);
		v.y += abs(sin(p)) * 0.05 * h;
		v.x += sin(ph) * 0.025 * h * yn;
	} else if (gait == 2) {
		// Vol : flotte au-dessus du sol, ondule lentement.
		v.y += 0.35 * h + sin(t * 2.2) * 0.08 * h;
		v.x += sin(t * 1.4 + yn * 2.5) * 0.05 * h * yn;
		v = pitch(v, 0.12);
	} else {
		// Reptation : une onde court le long du corps.
		float along = v.z / h;
		v.x += sin(ph - along * 5.0) * 0.09 * h;
		v.y += max(0.0, sin(ph * 2.0 - along * 5.0)) * 0.03 * h;
	}
	return v;
}

void vertex() {
	float h = max(height, 0.05);
	int state = int(INSTANCE_CUSTOM.x + 0.5);
	float t = INSTANCE_CUSTOM.y;
	vec3 v = VERTEX;
	vec3 n = NORMAL;
	float yn = clamp(v.y / h, 0.0, 1.0);
	if (state == 0) {
		v = locomotion(v, t, h);
	} else if (state == 3) {
		// Attaque : bond en avant, puis retour.
		float k = sin(clamp(t / 0.45, 0.0, 1.0) * PI);
		v = locomotion(v, t, h);
		v = pitch(v, k * 0.35);
		v.z += k * 0.15 * h * yn;
	} else if (state == 1) {
		// Sortie de terre : monte en tremblant.
		float p = clamp(t / 1.3, 0.0, 1.0);
		v.x += sin(t * 40.0) * 0.02 * h * (1.0 - p);
		v.y -= (1.0 - p) * (1.0 - p) * h * 1.05;
		if (gait == 2) {
			v.y += 0.35 * h * p;
		}
	} else {
		// Chute : bascule en arrière, puis s'enfonce dans le sol.
		float p = clamp(t / 0.55, 0.0, 1.0);
		float a = p * p * 1.45;
		if (gait == 2) {
			v.y += 0.35 * h * (1.0 - p);
		}
		v = pitch(v, -a);
		n = pitch(n, -a);
		v.y -= clamp((t - 0.7) / 0.8, 0.0, 1.0) * h * 0.7;
	}
	VERTEX = v;
	NORMAL = normalize(n);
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
	vec3 c = texture(albedo_tex, UV).rgb;
	float luma = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(luma), desaturate) * darken * tint.rgb;
	float g = noise(world_pos * 2.7) * 0.6 + noise(world_pos * 9.0) * 0.4;
	float low = clamp(1.0 - world_pos.y * 0.5, 0.0, 1.0);
	c *= mix(1.0, 0.6 + 0.4 * g, grime * low);
	ALBEDO = mix(c, vec3(1.0), flash * 0.75);
	ROUGHNESS = clamp(roughness_value + (g - 0.5) * 0.2, 0.0, 1.0);
	EMISSION = vec3(flash * 0.6);
	EMISSION += rim_color.rgb * rim_color.a * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), rim_power);
}
