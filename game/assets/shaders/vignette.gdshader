shader_type canvas_item;
// Vollbild-Overlay: Vignette + Tageszeit-Tönung (day: 0 = Tag, 1 = tiefe Nacht).

uniform float strength : hint_range(0.0, 1.0) = 0.32;
uniform float night : hint_range(0.0, 1.0) = 0.0;
uniform vec3 night_color = vec3(0.10, 0.14, 0.38);

void fragment() {
	vec2 p = UV - vec2(0.5);
	float v = smoothstep(0.18, 0.85, dot(p, p) * 2.4) * strength;
	vec3 col = mix(vec3(0.05, 0.04, 0.09), night_color, night);
	float a = clamp(v + night * 0.30, 0.0, 0.85);
	COLOR = vec4(col, a);
}
