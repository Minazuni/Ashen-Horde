shader_type spatial;
// Halo doux des sorts de zone : presque transparent au centre, seul le bord de la
// sphère (vu de profil) reste visible. Moins agressif qu'une sphère pleine additive.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec3 color : source_color = vec3(1.0);
// Intensité générale (0 = invisible). Animée par les scripts (apparition, fondu).
uniform float strength = 0.3;
// Plus grand = bord plus fin.
uniform float rim_power = 2.5;
// Voile très léger sur toute la surface, pour deviner la zone vue de dessus.
uniform float fill = 0.12;

void fragment() {
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float rim = pow(1.0 - facing, rim_power);
	ALBEDO = color;
	ALPHA = clamp((rim + fill) * strength, 0.0, 1.0);
}
