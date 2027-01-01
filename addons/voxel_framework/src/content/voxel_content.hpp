#pragma once

#include <cstdint>
#include <string>
#include <vector>

#include <godot_cpp/classes/array_mesh.hpp>
#include <godot_cpp/classes/material.hpp>
#include <godot_cpp/classes/resource.hpp>
#include <godot_cpp/classes/shader.hpp>
#include <godot_cpp/classes/shader_material.hpp>
#include <godot_cpp/classes/standard_material3d.hpp>
#include <godot_cpp/classes/texture2d.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/vector2.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>

#include "voxel_collision.hpp"
#include "voxel_mesh.hpp"
#include "voxel_csg.hpp"

namespace vx
{
	class VoxelShape : public godot::Resource
	{
		GDCLASS(VoxelShape, godot::Resource)

	private:
		godot::PackedStringArray _slots;
		godot::Array _polygons;

		[[nodiscard]] std::vector<CsgPolygon> _csg_polygons() const;
		void _set_csg_polygons(const std::vector<CsgPolygon> &polygons);
		void _register_slots(const std::vector<CsgPolygon> &polygons);

	protected:
		static void _bind_methods();

	public:
		VoxelShape() = default;

		void set_slots(const godot::PackedStringArray &slots);
		[[nodiscard]] godot::PackedStringArray get_slots() const;
		void set_polygons(const godot::Array &polygons);
		[[nodiscard]] godot::Array get_polygons() const;

		void clear();
		void make_box(float size = 1.0f);
		[[nodiscard]] int polygon_count() const;
		[[nodiscard]] godot::Dictionary get_polygon(int index) const;
		[[nodiscard]] godot::String get_face_name(int index) const;
		[[nodiscard]] godot::String set_face_name(int index, const godot::String &name);
		[[nodiscard]] godot::String set_face_slot(int index, const godot::String &slot);
		[[nodiscard]] godot::String set_face_uv(int index, int vertex_index, const godot::Vector2 &uv);
		[[nodiscard]] godot::PackedInt32Array get_face_triangles(int index) const;
		[[nodiscard]] godot::Dictionary get_shape_data() const;
		void set_shape_data(const godot::Dictionary &data);
		[[nodiscard]] godot::Array validate() const;
		[[nodiscard]] godot::Ref<godot::ArrayMesh> build_preview_mesh() const;
		[[nodiscard]] godot::Vector3 face_centroid(int index) const;
		[[nodiscard]] godot::Vector3 face_normal(int index) const;
		[[nodiscard]] godot::String push_pull_profile(const godot::PackedVector3Array &profile, const godot::Vector3 &normal, float depth, const godot::String &slot);
		[[nodiscard]] godot::String push_pull_profile_with_holes(const godot::PackedVector3Array &profile, const godot::Array &holes, const godot::Vector3 &normal, float depth, const godot::String &slot);
		[[nodiscard]] godot::String add_box(const godot::Vector3 &minimum, const godot::Vector3 &maximum);
		[[nodiscard]] godot::String subtract_box(const godot::Vector3 &minimum, const godot::Vector3 &maximum);
		[[nodiscard]] bool is_full_cube() const;
		[[nodiscard]] bool point_inside(const godot::Vector3 &point) const;
		[[nodiscard]] godot::Array get_shells() const;
		[[nodiscard]] godot::Dictionary get_mesh_info() const;

		[[nodiscard]] std::vector<godot::Vector3> polygon_positions(int index) const;
		[[nodiscard]] godot::String polygon_slot(int index) const;
		[[nodiscard]] std::vector<CsgPolygon> csg_polygons() const;
	};

	// Material asset: atlas PNG + tile grid + render parameters (no shader code/presets).
	class VoxelMaterial : public godot::Resource
	{
		GDCLASS(VoxelMaterial, godot::Resource)

	private:
		godot::String _material_id;
		godot::String _display_name = "material";
		godot::Ref<godot::Texture2D> _atlas_texture;
		int _atlas_columns = 1;
		int _atlas_rows = 1;
		godot::Color _tint{1.0f, 1.0f, 1.0f, 1.0f};
		float _roughness = 0.85f;
		float _metallic = 0.0f;
		godot::String _alpha_mode = "opaque";
		godot::String _cull_mode = "back";
		godot::Color _emission_color{0.0f, 0.0f, 0.0f, 1.0f};
		float _emission_energy = 0.0f;

	protected:
		static void _bind_methods();

	public:
		VoxelMaterial() = default;

		void set_material_id(const godot::String &id);
		[[nodiscard]] godot::String get_material_id() const;
		void set_display_name(const godot::String &name);
		[[nodiscard]] godot::String get_display_name() const;
		void set_atlas_texture(const godot::Ref<godot::Texture2D> &texture);
		[[nodiscard]] godot::Ref<godot::Texture2D> get_atlas_texture() const;
		void set_atlas_columns(int columns);
		[[nodiscard]] int get_atlas_columns() const;
		void set_atlas_rows(int rows);
		[[nodiscard]] int get_atlas_rows() const;
		void set_tint(const godot::Color &tint);
		[[nodiscard]] godot::Color get_tint() const;
		void set_roughness(float roughness);
		[[nodiscard]] float get_roughness() const;
		void set_metallic(float metallic);
		[[nodiscard]] float get_metallic() const;
		void set_alpha_mode(const godot::String &mode);
		[[nodiscard]] godot::String get_alpha_mode() const;
		void set_cull_mode(const godot::String &mode);
		[[nodiscard]] godot::String get_cull_mode() const;
		void set_emission_color(const godot::Color &color);
		[[nodiscard]] godot::Color get_emission_color() const;
		void set_emission_energy(float energy);
		[[nodiscard]] float get_emission_energy() const;

		[[nodiscard]] int get_alpha_mode_value() const noexcept;
		[[nodiscard]] bool is_alpha_blend() const noexcept;
		[[nodiscard]] godot::String render_group_key() const;
	};

	class VoxelDefinition : public godot::Resource
	{
		GDCLASS(VoxelDefinition, godot::Resource)

	private:
		int _registry_id = 0;
		godot::String _display_name = "voxel";
		godot::Ref<VoxelShape> _render_shape;
		godot::Ref<VoxelCollisionShape> _collision_shape;
		godot::String _material_id;
		godot::Dictionary _slots;
		godot::PackedStringArray _tags;
		godot::Dictionary _light;

	protected:
		static void _bind_methods();

	public:
		VoxelDefinition() = default;

		void set_registry_id(int id);
		[[nodiscard]] int get_registry_id() const;
		void set_display_name(const godot::String &name);
		[[nodiscard]] godot::String get_display_name() const;
		void set_render_shape(const godot::Ref<VoxelShape> &shape);
		[[nodiscard]] godot::Ref<VoxelShape> get_render_shape() const;
		void set_collision_shape(const godot::Ref<VoxelCollisionShape> &shape);
		[[nodiscard]] godot::Ref<VoxelCollisionShape> get_collision_shape() const;
		void set_material_id(const godot::String &material_id);
		[[nodiscard]] godot::String get_material_id() const;
		void set_slots(const godot::Dictionary &slots);
		[[nodiscard]] godot::Dictionary get_slots() const;
		void set_tags(const godot::PackedStringArray &tags);
		[[nodiscard]] godot::PackedStringArray get_tags() const;
		void set_light(const godot::Dictionary &light);
		[[nodiscard]] godot::Dictionary get_light() const;
	};

	class VoxelRegistry : public godot::Resource
	{
		GDCLASS(VoxelRegistry, godot::Resource)

	private:
		godot::Array _definitions;
		godot::Array _materials;
		mutable godot::Ref<godot::Shader> _shader_opaque;
		mutable godot::Ref<godot::Shader> _shader_blend;

		struct RenderGroups
		{
			std::vector<godot::Ref<VoxelMaterial>> representatives;
			std::vector<godot::String> keys;
		};
		mutable RenderGroups _render_groups_cache;
		mutable bool _render_groups_dirty = true;
		[[nodiscard]] const RenderGroups &_build_render_groups() const;
		[[nodiscard]] godot::Ref<godot::Shader> _get_base_shader(bool alpha_blend) const;

	protected:
		static void _bind_methods();

	public:
		VoxelRegistry() = default;

		void set_definitions(const godot::Array &definitions);
		[[nodiscard]] godot::Array get_definitions() const;
		void set_materials(const godot::Array &materials);
		[[nodiscard]] godot::Array get_materials() const;
		void add_material(const godot::Ref<VoxelMaterial> &material);
		[[nodiscard]] godot::Ref<VoxelMaterial> get_material(const godot::String &material_id) const;
		void add_definition(const godot::Ref<VoxelDefinition> &definition);
		[[nodiscard]] godot::Ref<VoxelDefinition> get_definition(int registry_id) const;
		[[nodiscard]] godot::PackedInt32Array get_definition_ids() const;
		[[nodiscard]] godot::Array validate() const;

		[[nodiscard]] MeshSpec make_mesh_spec() const;
		[[nodiscard]] CollisionSpec make_collision_spec() const;
		[[nodiscard]] godot::Ref<godot::ShaderMaterial> make_material_for_group(int group) const;
		[[nodiscard]] godot::Ref<godot::ShaderMaterial> make_fallback_material() const;
		[[nodiscard]] godot::Ref<godot::ArrayMesh> build_definition_mesh(const godot::Ref<VoxelDefinition> &definition, int orientation = 0) const;
		// Builds a volume from {size: Vector3i, ids: PackedInt32Array, orientations: PackedByteArray}
		// with optional neighbour volumes {"px","nx","py","ny","pz","nz"} and returns the
		// occlusion-meshed data grouped by render surface for tests/tools.
		[[nodiscard]] godot::Dictionary debug_mesh_volume(const godot::Dictionary &volume_data, const godot::Dictionary &neighbour_volumes = godot::Dictionary()) const;
	};

	[[nodiscard]] godot::Ref<godot::ArrayMesh> mesh_from_arrays(const MeshArrays &arrays, const std::vector<godot::Ref<godot::Material>> &group_materials, const godot::Ref<godot::Material> &fallback_material);
	[[nodiscard]] godot::Ref<godot::StandardMaterial3D> default_shape_material();
	[[nodiscard]] MeshSpec make_default_mesh_spec();
}
