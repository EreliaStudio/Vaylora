#pragma once

#include <atomic>
#include <cstddef>
#include <cstdint>
#include <functional>
#include <memory>
#include <shared_mutex>
#include <unordered_map>
#include <vector>

#include "voxel_mesh.hpp"

namespace vx
{
	inline constexpr float kOcclusionTolerance = 1.0e-5f;
	inline constexpr float kOcclusionClipDenominatorTolerance = 1.0e-12f;

	struct OcclusionTriangle
	{
		MeshVertex a;
		MeshVertex b;
		MeshVertex c;
	};

	struct OcclusionResult
	{
		std::vector<OcclusionTriangle> triangles;

		[[nodiscard]] bool empty() const noexcept
		{
			return triangles.empty();
		}
	};

	// Exact 2D clipping of source boundary polygons against blocker boundary polygons.
	// Both inputs are cell-local polygons in the same orientation; `blocker_outer` must be
	// the blocker's boundary polygons on the face opposite `direction`.
	[[nodiscard]] std::vector<ShapePolygon> clip_boundary_polygons(
		const std::vector<ShapePolygon> &source,
		const std::vector<ShapePolygon> &blocker_outer,
		int direction,
		float tolerance = kOcclusionTolerance);

	[[nodiscard]] OcclusionResult compute_occlusion(
		const OrientedShape &source,
		const OrientedShape &blocker,
		int direction,
		float tolerance = kOcclusionTolerance);

	// True when the blocker's opposite boundary face covers the whole unit square.
	[[nodiscard]] bool blocker_fully_occludes(
		const OrientedShape &blocker,
		int direction,
		float tolerance = kOcclusionTolerance);

	[[nodiscard]] inline std::uint64_t occlusion_cache_key(
		std::uint32_t source_index,
		std::uint8_t source_orientation,
		std::uint32_t blocker_index,
		std::uint8_t blocker_orientation,
		int direction) noexcept
	{
		return (static_cast<std::uint64_t>(source_index & 0xfffffu) << 29) |
			   (static_cast<std::uint64_t>(blocker_index & 0xfffffu) << 9) |
			   (static_cast<std::uint64_t>(source_orientation & 7u) << 6) |
			   (static_cast<std::uint64_t>(blocker_orientation & 7u) << 3) |
			   static_cast<std::uint64_t>(direction & 7);
	}

	/// Thread-safe, world-lifetime occlusion cache shared by all meshing workers.
	class OcclusionCache
	{
	public:
		[[nodiscard]] std::shared_ptr<const OcclusionResult> get(
			std::uint32_t source_index,
			std::uint8_t source_orientation,
			const OrientedShape &source,
			std::uint32_t blocker_index,
			std::uint8_t blocker_orientation,
			const OrientedShape &blocker,
			int direction,
			float tolerance = kOcclusionTolerance);

		void clear();
		[[nodiscard]] std::size_t entry_count() const;
		[[nodiscard]] std::uint64_t hits() const noexcept;
		[[nodiscard]] std::uint64_t misses() const noexcept;

	private:
		struct Key
		{
			std::uint64_t packed = 0;
			std::uint32_t tolerance_bits = 0;

			[[nodiscard]] bool operator==(const Key &other) const noexcept
			{
				return packed == other.packed && tolerance_bits == other.tolerance_bits;
			}
		};

		struct KeyHash
		{
			[[nodiscard]] std::size_t operator()(const Key &key) const noexcept
			{
				std::size_t seed = std::hash<std::uint64_t>{}(key.packed);
				seed ^= std::hash<std::uint32_t>{}(key.tolerance_bits) + 0x9e3779b9U + (seed << 6) + (seed >> 2);
				return seed;
			}
		};

		mutable std::shared_mutex _mutex;
		std::unordered_map<Key, std::shared_ptr<const OcclusionResult>, KeyHash> _entries;
		std::atomic<std::uint64_t> _hits{0};
		std::atomic<std::uint64_t> _misses{0};
	};
}
