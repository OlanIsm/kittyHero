shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;

uniform vec4 col_shallow : source_color = vec4(0.38, 0.79, 0.90, 1.0);
uniform vec4 col_deep : source_color = vec4(0.22, 0.61, 0.80, 1.0);
uniform vec4 col_caustic : source_color = vec4(0.64, 0.91, 0.98, 1.0);
uniform vec4 col_foam : source_color = vec4(0.96, 0.99, 1.0, 1.0);
uniform float is_stream : hint_range(0.0, 1.0) = 0.0;
uniform float flow_speed = 0.75;

varying vec2 world_xz;

void vertex() {
	world_xz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float wave_pattern(vec2 p, float t) {
	float v = sin(p.x * 2.4 + t * 1.4 + sin(p.y * 1.9 - t * 0.9))
	        + cos(p.y * 2.7 - t * 1.2 + cos(p.x * 2.1 + t * 0.8));
	return v * 0.5;
}

void fragment() {
	float edge_dist = 1.0;
	vec2 flow_p = world_xz;

	if (is_stream > 0.5) {
		// UV.x across stream width [0..1], flowing South (+Z) along UV.y
		edge_dist = min(UV.x, 1.0 - UV.x) * 2.0; // 0 at banks, 1 at center
		flow_p = vec2(world_xz.x * 1.3, world_xz.y - TIME * flow_speed * 1.8);
	} else {
		// Circular pond PlaneMesh/Cylinder top: UV centered at (0.5, 0.5)
		float r = length(UV - vec2(0.5)) * 2.0;
		if (r > 1.0) {
			discard;
		}
		edge_dist = clamp(1.0 - r, 0.0, 1.0);
		flow_p = world_xz + vec2(TIME * 0.18, -TIME * 0.12);
	}

	float ripple_wobble = sin(world_xz.x * 3.8 + TIME * 1.8) * 0.02 + cos(world_xz.y * 4.1 - TIME * 1.5) * 0.02;
	float ed = edge_dist + ripple_wobble;

	// Depth color gradient (shallow turquoise rim -> deeper cerulean center, translucent so Koi fish show!)
	float depth_t = smoothstep(0.04, 0.55, ed);
	vec3 water_col = mix(col_shallow.rgb, col_deep.rgb, depth_t);

	// Animated cel-shaded caustic ribbons
	float w = wave_pattern(flow_p * 1.15, TIME * flow_speed);
	float caustic_mask = smoothstep(0.56, 0.62, w);
	water_col = mix(water_col, col_caustic.rgb, caustic_mask * 0.42);

	// Sparkling cartoon sun glints
	float glint = wave_pattern(flow_p * 2.6 + vec2(4.2, 1.7), -TIME * 1.3);
	float glint_mask = smoothstep(0.84, 0.88, glint) * smoothstep(0.12, 0.25, ed);
	water_col = mix(water_col, col_foam.rgb, glint_mask * 0.75);

	// Animated concentric shoreline cartoon foam bands!
	float foam_outer = 1.0 - smoothstep(0.035, 0.065, ed);
	float pulse = fract(TIME * 0.42);
	float ring_pos = 0.06 + pulse * 0.14;
	float ring_alpha = (1.0 - pulse) * (1.0 - smoothstep(0.018, 0.035, abs(ed - ring_pos)));
	float foam = clamp(foam_outer + ring_alpha * 0.75, 0.0, 1.0);

	ALBEDO = mix(water_col, col_foam.rgb, foam);
	// Translucent interior (0.74) so swimming Koi fish beneath are clearly visible; opaque white on foam!
	ALPHA = mix(0.74, 0.96, clamp(foam + glint_mask * 0.5, 0.0, 1.0));
	ROUGHNESS = 0.15;
	SPECULAR = 0.35;
}
