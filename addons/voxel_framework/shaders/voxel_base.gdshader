shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_schlick_ggx;

// Fixed base voxel shader shipped with the addon. Packs and games never supply or override
// this shader; per-material parameters come from VoxelMaterial and per-vertex flipbook data
// comes from ARRAY_CUSTOM0 = (start_tile, frame_count, frame_stride, duration_seconds).

uniform sampler2D albedo_texture : source_color, filter_nearest, repeat_disable, hint_default_white;
uniform int atlas_columns = 1;
uniform int atlas_rows = 1;
uniform vec4 tint : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.85;
uniform float metallic : hint_range(0.0, 1.0) = 0.0;
// 0 = opaque, 1 = alpha scissor (cutoff 0.5), 2 = alpha blend.
uniform int alpha_mode = 0;
uniform bool cull_back = true;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;

void vertex() {
	vec4 flipbook = CUSTOM0;
	if (flipbook.y > 1.5 && flipbook.w > 0.0001) {
		float frame_index = floor(mod(TIME * flipbook.y / flipbook.w, flipbook.y));
		float start_tile = floor(flipbook.x + 0.5);
		float stride = floor(flipbook.z + 0.5);
		float cols = float(max(atlas_columns, 1));
		float rows = float(max(atlas_rows, 1));
		float base_tile = start_tile;
		float frame_tile = start_tile + frame_index * stride;
		vec2 base_origin = vec2(mod(base_tile, cols), floor(base_tile / cols));
		vec2 frame_origin = vec2(mod(frame_tile, cols), floor(frame_tile / cols));
		UV += (frame_origin - base_origin) / vec2(cols, rows);
	}
}

void fragment() {
	if (cull_back && !FRONT_FACING) {
		discard;
	}
	// Stay half a texel inside the atlas so edge-on quads never wrap or sample outside it.
	vec2 half_texel = 0.5 / vec2(textureSize(albedo_texture, 0));
	vec4 tex = texture(albedo_texture, clamp(UV, half_texel, vec2(1.0) - half_texel));
	if (alpha_mode == 1 && tex.a < 0.5) {
		discard;
	}
	vec4 color = tex * tint;
	ALBEDO = color.rgb;
	ROUGHNESS = roughness;
	METALLIC = metallic;
	EMISSION = emission_color.rgb * emission_energy;
#ifdef VOXEL_ALPHA_BLEND
	ALPHA = color.a;
#endif
}
