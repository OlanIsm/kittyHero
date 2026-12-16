shader_type canvas_item;

void fragment() {
	vec2 uv = UV - vec2(0.5);
	float dist = length(uv * vec2(1.12, 1.0));
	float vig = smoothstep(0.45, 0.92, dist);
	COLOR = vec4(0.06, 0.08, 0.14, vig * 0.18);
}
