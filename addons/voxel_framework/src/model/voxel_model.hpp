#pragma once

#include <cstdint>
#include <string>
#include <vector>

#include <godot_cpp/classes/array_mesh.hpp>
#include <godot_cpp/classes/image.hpp>
#include <godot_cpp/classes/resource.hpp>
#include <godot_cpp/classes/texture2d.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/color.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/vector3.hpp>

#include "voxel_csg.hpp"

namespace vx
{
	/// A rigid model part assembled from free geometric forms (boxes / prisms) combined
	/// with CSG. Its geometry is baked once and unwrapped into a generated UV texture
	/// sheet that can be repainted outside and re-imported.
	class VoxelModelPart : public godot::Resource
	{
		GDCLASS(VoxelModelPart, godot::Resource)

	private:
		godot::String _part_id = "part";
		godot::String _part_name = "Part";
		godot::Array _forms;
		godot::Array _slots;
		godot::Ref<godot::Texture2D> _texture;
		godot::Color _base_color{0.62f, 0.7f, 0.82f, 1.0f};
		float _pixels_per_unit = 64.0f;

		[[nodiscard]] std::vector<CsgPolygon> _bake_polygons() const;

	protected:
		static void _bind_methods();

	public:
		VoxelModelPart() = default;

		void set_part_id(const godot::String &id);
		[[nodiscard]] godot::String get_part_id() const;
		void set_part_name(const godot::String &name);
		[[nodiscard]] godot::String get_part_name() const;
		void set_forms(const godot::Array &forms);
		[[nodiscard]] godot::Array get_forms() const;
		void set_slots(const godot::Array &slots);
		[[nodiscard]] godot::Array get_slots() const;
		void set_texture(const godot::Ref<godot::Texture2D> &texture);
		[[nodiscard]] godot::Ref<godot::Texture2D> get_texture() const;
		void set_base_color(const godot::Color &color);
		[[nodiscard]] godot::Color get_base_color() const;
		void set_pixels_per_unit(float pixels_per_unit);
		[[nodiscard]] float get_pixels_per_unit() const;

		[[nodiscard]] godot::Array validate() const;
		[[nodiscard]] godot::Ref<godot::ArrayMesh> build_mesh() const;
		[[nodiscard]] godot::Ref<godot::Image> generate_texture(int size = 512) const;
		[[nodiscard]] godot::Dictionary get_bake_info() const;
		[[nodiscard]] godot::Array get_baked_faces() const;
		[[nodiscard]] godot::Vector3 get_slot_position(const godot::String &slot_name) const;
		[[nodiscard]] godot::Vector3 get_slot_rotation(const godot::String &slot_name) const;
	};

	/// A hierarchy of model parts attached through named articulation slots.
	/// Node dictionaries: {name, part_id, parent (-1 for root), slot, position, rotation (deg), scale}.
	class VoxelModel : public godot::Resource
	{
		GDCLASS(VoxelModel, godot::Resource)

	private:
		godot::String _model_id = "model";
		godot::String _model_name = "Model";
		godot::Array _nodes;

	protected:
		static void _bind_methods();

	public:
		void set_model_id(const godot::String &id);
		[[nodiscard]] godot::String get_model_id() const;
		void set_model_name(const godot::String &name);
		[[nodiscard]] godot::String get_model_name() const;
		void set_nodes(const godot::Array &nodes);
		[[nodiscard]] godot::Array get_nodes() const;
		[[nodiscard]] godot::Array validate() const;
	};

	/// Sparkle-style reusable animation. Tracks target a rotation at (node, slot) in degrees,
	/// or a translation / scale of a node. Keyframes interpolate each channel independently.
	/// Track dictionaries: {target, node, slot, keys: [{time, value: Vector3, interpolation}]}.
	class VoxelAnimation : public godot::Resource
	{
		GDCLASS(VoxelAnimation, godot::Resource)

	private:
		godot::String _animation_id = "animation";
		godot::String _animation_name = "Animation";
		godot::String _model_id;
		float _duration = 1.0f;
		bool _loop = true;
		godot::Array _tracks;

	protected:
		static void _bind_methods();

	public:
		void set_animation_id(const godot::String &id);
		[[nodiscard]] godot::String get_animation_id() const;
		void set_animation_name(const godot::String &name);
		[[nodiscard]] godot::String get_animation_name() const;
		void set_model_id(const godot::String &id);
		[[nodiscard]] godot::String get_model_id() const;
		void set_duration(float duration);
		[[nodiscard]] float get_duration() const;
		void set_loop(bool loop);
		[[nodiscard]] bool get_loop() const;
		void set_tracks(const godot::Array &tracks);
		[[nodiscard]] godot::Array get_tracks() const;
		[[nodiscard]] godot::Array validate() const;
	};
}
