#pragma once

#include <algorithm>
#include <array>
#include <cstdint>
#include <memory>
#include <string>
#include <unordered_map>
#include <vector>

#include <godot_cpp/variant/color.hpp>
#include <godot_cpp/variant/vector2.hpp>
#include <godot_cpp/variant/vector2i.hpp>
#include <godot_cpp/variant/vector3.hpp>
#include <godot_cpp/variant/vector3i.hpp>

namespace vx
{
	using godot::Color;
	using godot::Vector2;
	using godot::Vector2i;
	using godot::Vector3;
	using godot::Vector3i;

	// Direction order: +X, -X, +Y, -Y, +Z, -Z. `direction ^ 1` is the opposite face.
	inline constexpr int DirPx = 0;
	inline constexpr int DirNx = 1;
	inline constexpr int DirPy = 2;
	inline constexpr int DirNy = 3;
	inline constexpr int DirPz = 4;
	inline constexpr int DirNz = 5;
	inline constexpr int kDirectionCount = 6;

	[[nodiscard]] constexpr int opposite_dir(int direction) noexcept
	{
		return direction ^ 1;
	}

	struct DirectionInfo
	{
		int dx;
		int dy;
		int dz;
		Vector3 normal;
		Vector3 corners[4];
	};

	[[nodiscard]] const DirectionInfo &direction_info(int direction) noexcept;
	[[nodiscard]] const std::array<Vector2, 4> &quad_uvs() noexcept;

	struct Volume
	{
		Vector3i size{0, 0, 0};
		std::vector<int32_t> ids;
		// Per-cell orientation: bits 0-1 = horizontal turns (0..3), bit 2 = vertical flip.
		std::vector<std::uint8_t> orientations;

		[[nodiscard]] bool in_bounds(int x, int y, int z) const noexcept
		{
			return x >= 0 && y >= 0 && z >= 0 && x < size.x && y < size.y && z < size.z;
		}
		[[nodiscard]] int index(int x, int y, int z) const noexcept
		{
			return x + y * size.x + z * size.x * size.y;
		}
		[[nodiscard]] int32_t at(int x, int y, int z) const noexcept
		{
			return in_bounds(x, y, z) ? ids[static_cast<std::size_t>(index(x, y, z))] : 0;
		}
		[[nodiscard]] std::uint8_t orientation_at(int x, int y, int z) const noexcept
		{
			if (!in_bounds(x, y, z) || orientations.empty())
			{
				return 0;
			}
			return orientations[static_cast<std::size_t>(index(x, y, z))] & 7u;
		}
		void set(int x, int y, int z, int32_t id)
		{
			set_oriented(x, y, z, id, 0);
		}
		void set_oriented(int x, int y, int z, int32_t id, std::uint8_t orientation)
		{
			if (in_bounds(x, y, z))
			{
				const std::size_t cell = static_cast<std::size_t>(index(x, y, z));
				ids[cell] = id;
				if (orientations.size() == ids.size())
				{
					orientations[cell] = id == 0 ? 0 : (orientation & 7u);
				}
			}
		}
		void allocate(const Vector3i &new_size)
		{
			size = new_size;
			const std::size_t count = static_cast<std::size_t>(std::max(0, new_size.x) * std::max(0, new_size.y) * std::max(0, new_size.z));
			ids.assign(count, 0);
			orientations.assign(count, 0);
		}
		[[nodiscard]] int voxel_count() const noexcept
		{
			int count = 0;
			for (const int32_t id : ids)
			{
				count += id != 0 ? 1 : 0;
			}
			return count;
		}
	};

	using VolumePtr = std::shared_ptr<const Volume>;

	// Per-vertex flipbook data fed to the fixed base shader through ARRAY_CUSTOM0:
	// (start_tile, frame_count, frame_stride, duration_seconds). Static slots carry
	// frame_count = 1 and duration = 0.
	struct FlipbookData
	{
		float start_tile = 0.0f;
		float frame_count = 1.0f;
		float frame_stride = 1.0f;
		float duration = 0.0f;
	};

	// Interleaved, ready-to-copy mesh vertex. Tiles/UVs are baked at MeshSpec build.
	struct MeshVertex
	{
		Vector3 position{};
		Vector3 normal{0.0f, 1.0f, 0.0f};
		Vector2 uv{};
		FlipbookData flipbook{};
	};

	// Convex polygon in cell-local space. `boundary` is -1 for inner-shell polygons, or
	// 0..5 when all vertices lie on the corresponding unit-cube boundary plane (Sparkle rule).
	struct ShapePolygon
	{
		std::vector<MeshVertex> vertices;
		Vector3 normal{0.0f, 1.0f, 0.0f};
		int boundary = -1;
	};

	struct OrientedShape
	{
		std::array<std::vector<ShapePolygon>, kDirectionCount> outer;
		std::vector<ShapePolygon> inner;
		std::array<bool, kDirectionCount> has_outer{};
		bool has_inner = false;
		bool is_full_cube = false;
	};

	struct ShapeDefinition
	{
		int32_t id = 0;
		std::uint32_t index = 0;
		// Render group index within MeshSpec::render_group_count; the fallback shape uses
		// render_group_count as its sentinel group.
		std::int32_t render_group = 0;
		// Alpha-blend groups are translucent surfaces: they do not occlude neighbours.
		bool alpha_blend = false;
		// Indexed by (vertical_flip ? 4 : 0) | horizontal_turns (Sparkle convention).
		std::array<OrientedShape, 8> orientations;
	};

	// Immutable after finalize(); shared between worker threads and persistent meshers.
	struct MeshSpec
	{
		std::vector<ShapeDefinition> shapes;
		std::unordered_map<int32_t, std::uint32_t> shape_index;
		std::vector<const ShapeDefinition *> fast_lookup;
		std::int32_t render_group_count = 0;

		// Sorts definitions, assigns dense indices and appends the fallback cube last.
		void finalize(ShapeDefinition fallback, std::int32_t group_count = 0);
		[[nodiscard]] const ShapeDefinition *find_shape(int32_t id) const noexcept;
		[[nodiscard]] const ShapeDefinition &fallback_shape() const noexcept { return shapes.back(); }
		[[nodiscard]] bool has_shape(int32_t id) const noexcept { return find_shape(id) != nullptr; }
		[[nodiscard]] bool is_full_cube(int32_t id) const noexcept;
	};

	using MeshSpecPtr = std::shared_ptr<const MeshSpec>;

	// Sequential triangle list for one render group (material render parameters).
	struct SurfaceArrays
	{
		std::int32_t group = 0;
		bool alpha_blend = false;
		std::vector<MeshVertex> vertices;

		[[nodiscard]] int triangle_count() const noexcept
		{
			return static_cast<int>(vertices.size() / 3);
		}
	};

	// Sequential triangle lists grouped by render group. Clean break: no legacy opaque /
	// translucent buckets; alpha_blend surfaces are flagged per group and sorted last.
	struct MeshArrays
	{
		std::vector<SurfaceArrays> surfaces;

		[[nodiscard]] SurfaceArrays &surface(std::int32_t group, bool alpha_blend)
		{
			for (SurfaceArrays &entry : surfaces)
			{
				if (entry.group == group)
				{
					return entry;
				}
			}
			SurfaceArrays created;
			created.group = group;
			created.alpha_blend = alpha_blend;
			surfaces.push_back(std::move(created));
			return surfaces.back();
		}

		void sort_surfaces()
		{
			std::stable_sort(surfaces.begin(), surfaces.end(), [](const SurfaceArrays &a, const SurfaceArrays &b) {
				if (a.alpha_blend != b.alpha_blend)
				{
					return !a.alpha_blend;
				}
				return a.group < b.group;
			});
		}

		[[nodiscard]] int total_triangle_count() const noexcept
		{
			int count = 0;
			for (const SurfaceArrays &surface_entry : surfaces)
			{
				count += surface_entry.triangle_count();
			}
			return count;
		}

		[[nodiscard]] int alpha_blend_triangle_count() const noexcept
		{
			int count = 0;
			for (const SurfaceArrays &surface_entry : surfaces)
			{
				if (surface_entry.alpha_blend)
				{
					count += surface_entry.triangle_count();
				}
			}
			return count;
		}

		[[nodiscard]] int vertex_count() const noexcept
		{
			std::size_t count = 0;
			for (const SurfaceArrays &surface_entry : surfaces)
			{
				count += surface_entry.vertices.size();
			}
			return static_cast<int>(count);
		}

		[[nodiscard]] bool empty() const noexcept
		{
			for (const SurfaceArrays &surface_entry : surfaces)
			{
				if (!surface_entry.vertices.empty())
				{
					return false;
				}
			}
			return true;
		}
	};

	[[nodiscard]] Vector3 polygon_normal(const std::vector<Vector3> &polygon);

	[[nodiscard]] std::uint64_t volume_hash(const Volume &volume);
	[[nodiscard]] std::string hex_hash(std::uint64_t value);
}
