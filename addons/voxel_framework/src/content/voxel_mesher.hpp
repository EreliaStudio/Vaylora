#pragma once

#include <array>
#include <cstdint>
#include <memory>
#include <optional>
#include <unordered_map>
#include <vector>

#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/variant.hpp>

#include "voxel_mesh.hpp"
#include "voxel_occlusion.hpp"

namespace vx
{
	/// Immutable neighbour chunks indexed by direction (+X, -X, +Y, -Y, +Z, -Z).
	/// Null entries mean "not loaded / outside the streamed world" and are treated as air.
	struct NeighbourVolumes
	{
		std::array<VolumePtr, kDirectionCount> volumes{};
	};

	struct MeshStats
	{
		std::uint64_t cells = 0;
		std::uint64_t occupied_cells = 0;
		std::uint64_t outer_faces_emitted = 0;
		std::uint64_t outer_faces_clipped = 0;
		std::uint64_t outer_faces_fully_occluded = 0;
		std::uint64_t inner_emitted = 0;
		std::uint64_t inner_skipped_closed = 0;
		std::uint64_t isolated_cells = 0;
		std::uint64_t occlusion_local_hits = 0;
		std::uint64_t template_builds = 0;
		std::uint64_t triangles = 0;
		std::uint64_t surfaces = 0;
		std::uint64_t alpha_blend_triangles = 0;
	};

	[[nodiscard]] godot::Dictionary mesh_stats_to_dict(const MeshStats &stats);

	/// Persistent occlusion-aware mesher. Keeps per-shape/orientation templates and a
	/// thread-local tier of occlusion results in front of the shared world cache, so
	/// meshing consecutive chunks or remeshing after edits reuses all clipping work.
	/// One Mesher belongs to one thread (no internal locking).
	class Mesher
	{
	public:
		explicit Mesher(MeshSpecPtr spec, std::shared_ptr<OcclusionCache> cache = nullptr, float tolerance = kOcclusionTolerance);

		[[nodiscard]] MeshArrays build(
			const Volume &volume,
			const NeighbourVolumes &neighbours = {},
			bool cutaway = false,
			MeshStats *stats = nullptr);

		[[nodiscard]] const MeshSpecPtr &spec() const noexcept { return _spec; }
		[[nodiscard]] float tolerance() const noexcept { return _tolerance; }

	private:
		struct CellTemplate
		{
			const OrientedShape *shape = nullptr;
			std::uint32_t shape_index = 0;
			std::uint8_t orientation = 0;
			std::array<std::vector<MeshVertex>, kDirectionCount> outer;
			std::vector<MeshVertex> inner;
			std::vector<MeshVertex> isolated;
			std::array<bool, kDirectionCount> has_outer{};
			std::array<bool, kDirectionCount> full_face{};
			std::array<std::int8_t, kDirectionCount> fully_occludes{};
			bool isolated_built = false;
			bool has_geometry = false;
			bool has_inner = false;
			bool is_full_cube = false;
			bool alpha_blend = false;
			std::int32_t render_group = 0;
		};

		MeshSpecPtr _spec;
		std::shared_ptr<OcclusionCache> _cache;
		float _tolerance = kOcclusionTolerance;
		std::vector<std::array<std::optional<CellTemplate>, 8>> _templates;
		std::vector<CellTemplate *> _cell_templates;
		std::unordered_map<std::uint64_t, std::shared_ptr<const OcclusionResult>> _local_occlusion;
		static constexpr std::size_t kLocalOcclusionLimit = 4096;

		[[nodiscard]] CellTemplate &_get_template(const ShapeDefinition &shape, std::uint8_t orientation, MeshStats *stats);
		[[nodiscard]] const CellTemplate *_neighbour_template(
			const NeighbourVolumes &neighbours,
			int x,
			int y,
			int z,
			int direction,
			MeshStats *stats);
		[[nodiscard]] bool _fully_occludes(CellTemplate &blocker, int direction);
		[[nodiscard]] const OcclusionResult &_occlusion(
			const CellTemplate &source,
			const CellTemplate &blocker,
			int direction,
			MeshStats *stats);
		void _ensure_isolated(CellTemplate &entry);
	};

	[[nodiscard]] MeshArrays build_volume_mesh(const Volume &volume, const MeshSpec &spec, bool cutaway = false);
}
