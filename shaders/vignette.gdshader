shader_type canvas_item;

// Vignette sombre et léger grain de film, posés au-dessus de la 3D.
uniform float strength : hint_range(0.0, 1.0) = 0.6;
uniform float grain : hint_range(0.0, 0.2) = 0.035;

void fragment() {
	vec2 uv = UV - 0.5;
	uv.x *= SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x * 0.75;
	float vig = smoothstep(0.35, 0.95, length(uv) * 1.4);
	float n = fract(sin(dot(UV * (TIME + 1.0), vec2(12.9898, 78.233))) * 43758.5453);
	COLOR = vec4(0.0, 0.0, 0.0, clamp(vig * strength + (n - 0.5) * grain, 0.0, 1.0));
}
