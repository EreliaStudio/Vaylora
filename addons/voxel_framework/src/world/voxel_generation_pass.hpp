#pragma once

#include <cstdint>

#include <godot_cpp/variant/vector3i.hpp>

#include "voxel_mesh.hpp"

namespace vx
{
	/// Generic column data visible to native generation passes. The framework owns the cache
	/// and lifecycle; passes only read/write fields/data/state through this interface.
	struct NativeGenerationColumn
	{
		int x = 0;
		int z = 0;
		int height = 0;
		bool has_height = false;
		std::vector<double> fields;
		std::vector<std::uint8_t> data;
		std::vector<std::uint8_t> state;
	};

	/// Generic per-chunk working context handed to native generation passes. The framework
	/// provides the working volume, column cache access and generic services; it contains no
	/// noise, terrain, biome, prefab or structure implementation itself.
	class NativeGenerationContext
	{
	public:
		virtual ~NativeGenerationContext() = default;

		[[nodiscard]] virtual godot::Vector3i coord() const noexcept = 0;
		[[nodiscard]] virtual int size() const noexcept = 0;
		[[nodiscard]] virtual int seed() const noexcept = 0;
		[[nodiscard]] virtual godot::Vector3i origin() const noexcept = 0;

		[[nodiscard]] virtual int get_voxel(int lx, int ly, int lz) const noexcept = 0;
		virtual void set_voxel(int lx, int ly, int lz, int id, int turns = 0, bool flip = false) noexcept = 0;
		virtual void fill_box(godot::Vector3i from, godot::Vector3i to, int id, int turns = 0, bool flip = false) noexcept = 0;

		[[nodiscard]] virtual NativeGenerationColumn &column(int world_x, int world_z, int seed) = 0;
		[[nodiscard]] virtual Volume &volume() noexcept = 0;
	};

	/// Base interface for a native C++ generation pass. Games/modules implement concrete
	/// passes in their own native code; the framework only defines this interface and the
	/// generic pipeline/column/prefab services around it.
	class NativeGenerationPass
	{
	public:
		virtual ~NativeGenerationPass() = default;
		[[nodiscard]] virtual const char *pass_name() const noexcept { return "pass"; }
		virtual void prepare_generation(int /*seed*/) {}

		/// Column pass interface (optional): return true and populate `column` once per
		/// (x, z) world column. The framework caches columns and evicts/recomputes them.
		[[nodiscard]] virtual bool provides_columns() const noexcept { return false; }
		virtual void populate_column(NativeGenerationColumn & /*column*/, int /*seed*/) {}

		/// Per-chunk pass: read previous pass output / columns and write voxels.
		virtual void apply(NativeGenerationContext &context) = 0;
	};
}
