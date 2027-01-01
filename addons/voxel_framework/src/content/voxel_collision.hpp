#pragma once

#include <array>
#include <cstdint>
#include <memory>
#include <string>
#include <unordered_map>
#include <vector>

#include <godot_cpp/classes/array_mesh.hpp>
#include <godot_cpp/classes/resource.hpp>
#include <godot_cpp/variant/array.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/vector3.hpp>

#include "voxel_csg.hpp"
#include "voxel_mesh.hpp"

namespace vx
{
	using godot::Vector3;

	// Geometry-only collision shape (no slots, UVs, materials or textures). Operations are
	// baked into final convex polygons; the editor uses the same resource.
	class VoxelCollisionShape : public godot::Resource
	{
		GDCLASS(VoxelCollisionShape, godot::Resource)

	private:
		godot::Array _polygons;

		[[nodiscard]] std::vector<CsgPolygon> _csg_polygons() const;
		void _set_csg_polygons(const std::vector<CsgPolygon> &polygons);

	protected:
		static void _bind_methods();

	public:
		VoxelCollisionShape() = default;

		void set_collision_data(const godot::Dictionary &data);
		[[nodiscard]] godot::Dictionary get_collision_data() const;
		void set_polygons(const godot::Array &polygons);
		[[nodiscard]] godot::Array get_polygons() const;

		void clear();
		void make_box(const godot::Vector3 &minimum = godot::Vector3(0, 0, 0), const godot::Vector3 &maximum = godot::Vector3(1, 1, 1));
		[[nodiscard]] int polygon_count() const;
		[[nodiscard]] godot::Dictionary get_polygon(int index) const;
		[[nodiscard]] godot::Array validate() const;
		[[nodiscard]] godot::Ref<godot::ArrayMesh> build_preview_mesh() const;
		[[nodiscard]] godot::Vector3 face_centroid(int index) const;
		[[nodiscard]] godot::Vector3 face_normal(int index) const;
		[[nodiscard]] godot::String push_pull_profile(const godot::PackedVector3Array &profile, const godot::Vector3 &normal, float depth);
		[[nodiscard]] godot::String add_box(const godot::Vector3 &minimum, const godot::Vector3 &maximum);
		[[nodiscard]] godot::String subtract_box(const godot::Vector3 &minimum, const godot::Vector3 &maximum);
		[[nodiscard]] godot::String add_convex_prism(const godot::Vector3 &center, int sides, float radius, float height, float rotation_y_degrees = 0.0f);
		[[nodiscard]] bool is_full_cube() const;
		[[nodiscard]] bool point_inside(const godot::Vector3 &point) const;

		[[nodiscard]] std::vector<CsgPolygon> csg_polygons() const;
	};

	[[nodiscard]] std::uint64_t collision_geometry_hash(const std::vector<CsgPolygon> &polygons);
	[[nodiscard]] std::vector<CsgPolygon> orient_collision_polygons(const std::vector<CsgPolygon> &polygons, int turns, bool flipped);

	struct CollisionShapeSpec
	{
		std::uint64_t key_hash = 0;
		bool full_cube = false;
		std::array<std::vector<std::vector<Vector3>>, 8> faces;
	};

	struct CollisionSpec
	{
		std::vector<CollisionShapeSpec> shapes;
		// voxel registry id -> shape index in `shapes` (absent = no collision).
		std::unordered_map<int32_t, int32_t> voxel_shape;
		// Dense cache for low voxel ids (same fast-lookup idea as MeshSpec).
		std::vector<int32_t> voxel_shape_fast;
		std::uint64_t version_hash = 0;

		[[nodiscard]] int32_t shape_for_voxel(int32_t voxel_id) const noexcept;
		[[nodiscard]] std::uint64_t cell_key(int32_t voxel_id, std::uint8_t orientation) const noexcept;
	};
	using CollisionSpecPtr = std::shared_ptr<const CollisionSpec>;

	struct CollisionBox
	{
		Vector3 minimum{};
		Vector3 maximum{};
	};

	struct CollisionBuildStats
	{
		int boxes = 0;
		int shapes = 0;
		int triangles = 0;
		int naive_triangles = 0;
	};

	struct CollisionBuildResult
	{
		std::vector<CollisionBox> boxes;
		std::vector<Vector3> concave_triangles;
		CollisionBuildStats stats;
	};

	[[nodiscard]] std::uint64_t collision_chunk_signature(const Volume &volume, const CollisionSpec &spec);
	[[nodiscard]] std::uint64_t collision_volume_signature(const Volume &volume, const CollisionSpec &spec, float voxel_size);
	[[nodiscard]] CollisionBuildResult build_chunk_collision(const Volume &volume, const CollisionSpec &spec, float voxel_size);
}
