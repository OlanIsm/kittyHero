shader_type spatial;

// Unified Iconic "Sunlit Matcha & Biscuit Sand" Palette
uniform vec4 col_grass : source_color = vec4(0.40, 0.75, 0.44, 1.0);
uniform vec4 col_grass_rim : source_color = vec4(0.61, 0.88, 0.54, 1.0);
uniform vec4 col_grass_outline : source_color = vec4(0.18, 0.42, 0.28, 1.0);
uniform vec4 col_grass_speck_dark : source_color = vec4(0.29, 0.62, 0.36, 1.0);
uniform vec4 col_grass_speck_light : source_color = vec4(0.55, 0.84, 0.50, 1.0);
uniform vec4 col_road : source_color = vec4(0.87, 0.77, 0.55, 1.0);
uniform vec4 col_road_shade : source_color = vec4(0.77, 0.66, 0.44, 1.0);
uniform vec4 col_road_spot : source_color = vec4(0.70, 0.59, 0.39, 1.0);
uniform vec4 col_creek_bed : source_color = vec4(0.56, 0.54, 0.50, 1.0);

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float sd_segment(vec2 p, vec2 a, vec2 b, float r) {
	vec2 pa = p - a;
	vec2 ba = b - a;
	float h = clamp(dot(pa, ba) / dot(ba, ba), 0.0, 1.0);
	return length(pa - ba * h) - r;
}

float sd_rbox(vec2 p, vec2 c, vec2 b, float r) {
	vec2 q = abs(p - c) - b + vec2(r);
	return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}

float smin(float a, float b, float k) {
	float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0);
	return mix(b, a, h) - k * h * (1.0 - h);
}

float creek_sdf(vec2 p) {
	// Gently meandering North-to-Pond Creek along x ~ 11.5 (from z=-38 down into Pond at (11.5, 6.2))
	float d_stream = sd_segment(p, vec2(11.5, -38.0), vec2(11.5, 5.2), 1.55);
	float d_pond = length((p - vec2(11.5, 6.2)) * vec2(1.0, 1.06)) - 4.45;
	return smin(d_stream, d_pond, 1.2);
}

float road_sdf(vec2 p) {
	// 1. Cozy rounded village courtyard in front of Kitty's Cottage
	float d = sd_rbox(p, vec2(0.2, 0.6), vec2(4.0, 2.1), 1.6);
	d = smin(d, sd_segment(p, vec2(0.2, -2.2), vec2(0.2, 0.5), 1.10), 0.75);

	// 2. Winding West trail to Cliff Staircase
	d = smin(d, sd_segment(p, vec2(-2.8, 0.7), vec2(-6.6, 1.8), 1.10), 0.9);
	d = smin(d, sd_segment(p, vec2(-6.6, 1.8), vec2(-9.8, 2.4), 1.15), 0.8);

	// 3. East Trail to Wooden Creek Footbridge (at x=11.5, z=-0.6) & Koi Pond Pier (at x=7.6, z=5.4)
	d = smin(d, sd_segment(p, vec2(3.6, 0.5), vec2(9.3, -0.6), 1.08), 0.9);
	// Branch to Koi Pond Wooden Fishing Pier
	d = smin(d, sd_segment(p, vec2(5.8, 0.2), vec2(7.3, 5.4), 1.02), 0.85);

	// 4. Across the Creek Footbridge -> North-East Ancient Cat Shrine & South-East Sakura Picnic Grove!
	d = smin(d, sd_segment(p, vec2(13.7, -0.6), vec2(18.2, -5.2), 1.08), 0.9);
	d = smin(d, sd_segment(p, vec2(18.2, -5.2), vec2(19.5, -11.5), 1.10), 0.9);
	// Circular Cat Shrine Sanctuary Plaza at (19.5, -14.2)
	d = smin(d, length(p - vec2(19.5, -14.2)) - 3.6, 1.0);
	// Branch South-East to Sakura Blossom Picnic Grove at (18.2, 4.8)
	d = smin(d, sd_segment(p, vec2(14.6, -0.8), vec2(17.8, 3.8), 1.02), 0.85);

	// 5. South Meadow S-Curve Trail -> Bibi Nori's Cozy Bakery & Taiyaki Market Plaza at (0.6, 17.5)!
	d = smin(d, sd_segment(p, vec2(0.4, 2.0), vec2(-0.6, 8.2), 1.15), 0.9);
	d = smin(d, sd_segment(p, vec2(-0.6, 8.2), vec2(0.6, 15.0), 1.15), 0.9);
	d = smin(d, sd_rbox(p, vec2(0.6, 17.6), vec2(4.4, 2.6), 1.7), 1.0);

	return d;
}

void fragment() {
	vec2 p = world_xz;
	float scallop = sin(p.x * 5.2 + sin(p.y * 3.1)) * 0.055 + sin(p.y * 5.8 - cos(p.x * 2.7)) * 0.055;
	float d_road = road_sdf(p) + scallop;
	float d_creek = creek_sdf(p) + scallop * 0.8;

	// Combine sandy shoreline/roads around creek & pond
	float d = min(d_road, d_creek - 0.35);
	float aa = clamp(fwidth(d) * 1.1, 0.008, 0.04);

	vec3 road_col = col_road.rgb;
	float edge_shade = 1.0 - smoothstep(-0.11, -0.02, d);
	road_col = mix(col_road_shade.rgb, road_col, edge_shade);

	vec2 rcell = floor(p * 1.6);
	vec2 rf = fract(p * 1.6) - 0.5;
	float rh = hash21(rcell);
	if (rh > 0.88 && d < -0.32) {
		float blob = length(rf * vec2(1.0, 1.35)) + sin(atan(rf.y, rf.x) * 5.0) * 0.05;
		float mask = 1.0 - smoothstep(0.22, 0.25, blob);
		road_col = mix(road_col, col_road_spot.rgb, mask);
	}

	// Submerged pebble creek/pond bed under translucent water!
	float in_creek = 1.0 - smoothstep(-0.08, 0.12, d_creek);
	road_col = mix(road_col, col_creek_bed.rgb, in_creek);

	vec3 grass_col = col_grass.rgb;
	vec2 gcell = floor(p * 4.5);
	vec2 gf = fract(p * 4.5);
	float gh = hash21(gcell);
	if (gh > 0.945 && d > 0.25) {
		if (gf.x > 0.25 && gf.x < 0.75 && gf.y > 0.30 && gf.y < 0.65) {
			grass_col = (gh > 0.975) ? col_grass_speck_light.rgb : col_grass_speck_dark.rgb;
		}
	}

	float t_outline = smoothstep(-aa, aa, d);
	float t_rim = smoothstep(0.075 - aa, 0.075 + aa, d);
	float t_grass = smoothstep(0.205 - aa, 0.205 + aa, d);

	vec3 col = mix(road_col, col_grass_outline.rgb, t_outline);
	col = mix(col, col_grass_rim.rgb, t_rim);
	col = mix(col, grass_col, t_grass);

	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
