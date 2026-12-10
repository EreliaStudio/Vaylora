#pragma once
#include "voxel/definition.hpp"
#include "voxel/volume.hpp"
#include "world/generator.hpp"
#include "world/shape.hpp"
#include "world/vlr_chunk.hpp"
#include "world/world_configuration.hpp"
#include <algorithm>
#include <cstdint>
#include <map>
#include <memory>
#include <mutex>
#include <stdexcept>

namespace vlr
{
	class VLRGenerationData
	{
		std::mutex _mutex;
		std::map<spk::World::ChunkCoordinate, std::unique_ptr<spk::Voxel::Volume::Builder>> _volumes;

	public:
		const spk::Voxel::Definition::Registry definitions;
		const WorldConfiguration configuration;

		VLRGenerationData(const spk::Voxel::Definition::Registry &registry, WorldConfiguration config) :
			definitions(registry),
			configuration(config)
		{
		}
		void prepare(const spk::World::ChunkCoordinate &coordinate)
		{
			auto builder = std::make_unique<spk::Voxel::Volume::Builder>(spk::Vector3UInt{16, 16, 16});
			builder->bind(definitions);
			const std::scoped_lock lock(_mutex);
			if (!_volumes.try_emplace(coordinate, std::move(builder)).second)
			{
				throw std::logic_error("Concurrent generation of the same Vaylora chunk");
			}
		}
		spk::Voxel::Volume::Builder &volume(const spk::World::ChunkCoordinate &coordinate)
		{
			const std::scoped_lock lock(_mutex);
			return *_volumes.at(coordinate);
		}
		void clean(const spk::World::ChunkCoordinate &coordinate) noexcept
		{
			const std::scoped_lock lock(_mutex);
			_volumes.erase(coordinate);
		}
		void flush()
		{
			const std::scoped_lock lock(_mutex);
			_volumes.clear();
		}
	};

	using GeneratorBase = spk::World::Generator<Chunk, VLRGenerationData>;

	class GenerationPass : public GeneratorBase::Pass
	{
	protected:
		virtual void generate(const spk::World::ChunkCoordinate &coordinate, const WorldConfiguration &config, spk::Voxel::Volume::Builder &volume) const = 0;

	public:
		spk::Task<void>::Routine apply(const spk::World::ChunkCoordinate &coordinate, Context &context) final
		{
			generate(coordinate, context.data().configuration, context.data().volume(coordinate));
			co_return;
		}
	};
	class FlatGroundPass final : public GenerationPass
	{
	public:
		Mask mask() const override
		{
			return 1;
		}

	protected:
		void generate(const spk::World::ChunkCoordinate &c, const WorldConfiguration &config, spk::Voxel::Volume::Builder &volume) const override
		{
			if (c.y != -1)
			{
				return;
			}
			for (unsigned z = 0; z < 16; ++z)
			{
				for (unsigned x = 0; x < 16; ++x)
				{
					if (c.x * 16 + int(x) < static_cast<int>(config.size.x) &&
						c.z * 16 + int(z) < static_cast<int>(config.size.y))
					{
						volume.set({x, 15, z}, 1);
					}
				}
			}
		}
	};
	class ShowcasePass final : public GenerationPass
	{
	public:
		Mask mask() const override
		{
			return 2;
		}
		Mask dependencyMask() const override
		{
			return 1;
		}

	protected:
		void generate(const spk::World::ChunkCoordinate &c, const WorldConfiguration &config, spk::Voxel::Volume::Builder &volume) const override
		{
			if (!config.flatShowcase || c.y != 0 || c.x != 0 || c.z != 0)
			{
				return;
			}
			for (unsigned z = 0; z < 16 && z < config.size.y; ++z)
			{
				for (unsigned x = 0; x < 16 && x < config.size.x; ++x)
				{
					if (x == 14 && z >= 3 && z <= 12)
					{
						for (unsigned y = 0; y < 3 && int(y) <= config.maxY; ++y)
						{
							volume.set({x, y, z}, 2);
						}
						continue;
					}
					if (z < 3 || z > 12)
					{
						continue;
					}
					const bool ascending = z <= 7;
					const unsigned base = ascending ? z - 3 : 12 - z;
					const auto orientation = ascending ? Shape::Horizontal::ZPositive : Shape::Horizontal::ZNegative;
					if ((x >= 2 && x <= 3) || (x >= 6 && x <= 7))
					{
						for (unsigned y = 0; y < base && int(y) <= config.maxY; ++y)
						{
							volume.set({x, y, z}, 2);
						}
						if (int(base) <= config.maxY)
						{
							volume.set({x, base, z}, x <= 3 ? 4 : 3, orientation);
						}
					}
					else if (x >= 10 && x <= 11)
					{
						const unsigned halfHeight = base + 1;
						for (unsigned y = 0; y < halfHeight / 2 && int(y) <= config.maxY; ++y)
						{
							volume.set({x, y, z}, 2);
						}
						if (halfHeight % 2 && int(halfHeight / 2) <= config.maxY)
						{
							volume.set({x, halfHeight / 2, z}, 5);
						}
					}
				}
			}
		}
	};
	class Generator final : public GeneratorBase
	{
	protected:
		bool _prepareGenerationData(const spk::World::ChunkCoordinate &c, VLRGenerationData &data) override
		{
			const auto &config = data.configuration;
			if (!contains(config, c))
			{
				return false;
			}
			data.prepare(c);
			return true;
		}
		Chunk _instantiateChunk(const spk::World::ChunkCoordinate &c, VLRGenerationData &data) override
		{
			Chunk chunk;
			chunk.setVolume(data.volume(c).build());
			return chunk;
		}
		void _cleanGenerationData(const spk::World::ChunkCoordinate &c, VLRGenerationData &data) noexcept override
		{
			data.clean(c);
		}

	public:
		static bool contains(const WorldConfiguration &config, const spk::World::ChunkCoordinate &coordinate)
		{
			return (coordinate.y == -1 || coordinate.y == 0) && coordinate.x >= 0 && coordinate.z >= 0 &&
				   static_cast<std::int64_t>(coordinate.x) * Chunk::Size.x < config.size.x &&
				   static_cast<std::int64_t>(coordinate.z) * Chunk::Size.z < config.size.y;
		}

		explicit Generator(const spk::Voxel::Definition::Registry &definitions, WorldConfiguration config = {}) :
			GeneratorBase(definitions, config)
		{
			addPass<FlatGroundPass>();
			addPass<ShowcasePass>();
		}
	};
	using VLRGenerator = Generator;
}
