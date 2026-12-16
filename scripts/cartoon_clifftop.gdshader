shader_type spatial;

uniform vec4 col_grass : source_color = vec4(0.39, 0.76, 0.43, 1.0);
uniform vec4 col_grass_rim : source_color = vec4(0.58, 0.88, 0.52, 1.0);
uniform vec4 col_grass_outline : source_color = vec4(0.18, 0.43, 0.26, 1.0);
uniform vec4 col_road : source_color = vec4(0.83, 0.73, 0.49, 1.0);

varying vec2 local_xz;

void vertex() {
	local_xz = VERTEX.xz;
}

float sd_segment(vec2 p, vec2 a, vec2 b, float r) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h) - r;
}

void fragment() {
	vec2 p = local_xz;
	float scallop = sin(p.x * 5.5) * 0.045 + sin(p.y * 5.5) * 0.045;

	// Distance inward from the 9.0 x 7.5 cliff top perimeter
	vec2 half_ext = vec2(4.5, 3.75);
	vec2 edge_dist = half_ext - abs(p);
	float d_cliff_edge = min(edge_dist.x, edge_dist.y) + scallop * 0.6;

	// Cute curved sandy overlook path from top of stairs (x = +2.2, z = +3.75) into cliff center
	float d_path = sd_segment(p, vec2(2.2, 3.85), vec2(1.4, 1.2), 1.05);
	d_path = min(d_path, sd_segment(p, vec2(1.4, 1.2), vec2(-0.8, -0.4), 1.15)) + scallop;

	float aa = clamp(fwidth(d_path) * 1.1, 0.008, 0.035);

	// Cliff perimeter cartoon grass rim (dark lip -> bright mint rim -> flat grass)
	vec3 grass_col = col_grass.rgb;
	grass_col = mix(col_grass_rim.rgb, grass_col, smoothstep(0.22 - aa, 0.22 + aa, d_cliff_edge));
	grass_col = mix(col_grass_outline.rgb, grass_col, smoothstep(0.07 - aa, 0.07 + aa, d_cliff_edge));

	// Overlay cliff-top sandy path with matching triple-band cartoon border
	vec3 col = mix(col_road.rgb, col_grass_outline.rgb, smoothstep(-aa, aa, d_path));
	col = mix(col, col_grass_rim.rgb, smoothstep(0.075 - aa, 0.075 + aa, d_path));
	col = mix(col, grass_col, smoothstep(0.195 - aa, 0.195 + aa, d_path));

	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
