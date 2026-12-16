shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_disabled;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform float wind_strength = 0.16;
uniform float wind_speed = 1.55;
uniform float is_billboard : hint_range(0.0, 1.0) = 1.0;

instance uniform float occlude_alpha : hint_range(0.15, 1.0) = 1.0;

void vertex() {
	vec3 world_origin = MODEL_MATRIX[3].xyz;
	float height_mask = pow(clamp(1.0 - UV.y, 0.0, 1.0), 1.45);
	float phase = world_origin.x * 0.48 + world_origin.z * 0.37;
	float sway = sin(TIME * wind_speed + phase) * wind_strength
	           + sin(TIME * (wind_speed * 1.85) + phase * 1.6) * (wind_strength * 0.32);

	if (is_billboard > 0.5) {
		// Keep the sprite facing the same way in the camera and shadow passes.
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(
			vec4(normalize(cross(vec3(0.0, 1.0, 0.0), MAIN_CAM_INV_VIEW_MATRIX[2].xyz)), 0.0),
			vec4(0.0, 1.0, 0.0, 0.0),
			vec4(normalize(cross(MAIN_CAM_INV_VIEW_MATRIX[0].xyz, vec3(0.0, 1.0, 0.0))), 0.0),
			MODEL_MATRIX[3]
		);
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}

	VERTEX.x += sway * height_mask;
	VERTEX.y -= abs(sway) * 0.06 * height_mask;
}

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	if (tex.a < 0.15) {
		discard;
	}
	ALBEDO = tex.rgb;
	ALPHA = tex.a * occlude_alpha;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
