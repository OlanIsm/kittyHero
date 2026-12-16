shader_type canvas_item;

uniform float radius : hint_range(0.0, 1.5) = 1.4;
uniform float softness : hint_range(0.001, 0.15) = 0.025;
uniform vec2 center = vec2(0.5, 0.5);
uniform float aspect = 1.7778;

void fragment() {
	vec2 d = UV - center;
	d.x *= aspect;
	float dist = length(d);
	float alpha = smoothstep(radius - softness, radius + softness, dist);
	COLOR = vec4(0.03, 0.03, 0.05, alpha);
}
