shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

// Editor ground-grid overlay. The grid stays behind all opaque preview geometry
// (shape/collision/part geometry, slots) even when its plane is geometrically in front
// of the model from the camera, so it never draws lines across the part being edited.
// Opaque geometry is found through the Forward+ depth texture: any grid pixel covered
// by model geometry is discarded; background pixels (linear depth ~= camera far) keep
// the grid. Preview camera far is 200 and edited content stays well under 100 units.

uniform vec4 grid_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform float occluder_depth_limit = 100.0;

void fragment() {
	vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, texture(depth_texture, SCREEN_UV).x);
	vec4 view_position = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
	view_position.xyz /= view_position.w;
	float linear_depth = -view_position.z;
	if (linear_depth < occluder_depth_limit) {
		discard;
	}
	ALBEDO = grid_color.rgb;
	ALPHA = grid_color.a;
}
