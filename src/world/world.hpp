#pragma once
#include "world/chunk_collection.hpp"
#include "world/local_chunk_requester.hpp"
#include "world/world_streaming_system.hpp"
#include "exception.hpp"
#include "world/occupancy_registry.hpp"
#include "world/shape.hpp"
#include "world/vlr_generator.hpp"
#include "world/voxel.hpp"
#include <algorithm>
#include <cmath>
#include <chrono>
#include <thread>
#include <map>
#include <optional>
#include <vector>

namespace vlr
{
	namespace Movement
	{
		class System;
	}

	class World
	{
	public:
		using StreamingSystem = spk::World::WorldStreamingSystem<Chunk>;

	private:
		friend class Movement::System;
		WorldConfiguration _configuration;
		spk::Voxel::Definition::Registry _definitions;
		Generator _generator;
		spk::WorkerPool _generationWorkers{2};
		spk::World::LocalChunkRequester<Chunk, VLRGenerationData> _requester;
		spk::World::ChunkCollection<Chunk> _chunks;
		spk::World::ChunkCollection<Chunk>::EditionContract _chunkEdition;
		std::map<unsigned, Shape> _shapes;
		OccupancyRegistry _occupancy;
		const Shape &shape(unsigned id)
		{
			auto it = _shapes.find(id);
			if (it == _shapes.end())
			{
				it = _shapes.try_emplace(id, _definitions.at(id).shape()).first;
			}
			return it->second;
		}
		static bool connected(const spk::Vector3Int &from, const Navigation::Graph::Cell &a, const spk::Vector3Int &to, const Navigation::Graph::Cell &b, std::size_t direction)
		{
			const float fromEdge = a.heights[direction];
			const float toEdge = b.heights[Cardinal4::opposite(direction)];
			if (fromEdge == Navigation::Graph::Cell::MissingSurface || toEdge == Navigation::Graph::Cell::MissingSurface)
			{
				return false;
			}
			constexpr float MaximumStep = .5001f;
			return std::abs((from.y + fromEdge) - (to.y + toEdge)) <= MaximumStep &&
				   std::abs((from.y + a.heights[Navigation::Graph::Cell::Center]) - (to.y + b.heights[Navigation::Graph::Cell::Center])) <= 1.0001f;
		}

		float headroom(const spk::Vector3Int &coordinate, const Navigation::Graph::Cell &cell)
		{
			const float floor = coordinate.y + *std::max_element(cell.heights.begin(), cell.heights.end());
			for (int dy = 1; dy <= static_cast<int>(Navigation::Graph::Cell::MaximumHeadroom); ++dy)
			{
				const spk::Vector3Int overheadCoordinate{coordinate.x, coordinate.y + dy, coordinate.z};
				const auto overheadChunk = Chunk::worldToChunkCoordinate(overheadCoordinate);
				if (Generator::contains(_configuration, overheadChunk) && !_chunks.contains(overheadChunk))
				{
					return 0.f;
				}
				const auto overhead = voxel(overheadCoordinate);
				if (overhead.isAir())
				{
					continue;
				}
				const auto &bottom = shape(overhead.id()).surfaces(overhead.horizontal(), overhead.vertical()).bottom;
				float underside = bottom.center.value_or(1.f);
				bool sampled = bottom.center.has_value();
				for (const auto &edge : bottom.edges)
				{
					if (edge)
					{
						underside = std::min(underside, *edge);
						sampled = true;
					}
				}
				if (!sampled)
				{
					underside = 0.f;
				}
				return std::min(Navigation::Graph::Cell::MaximumHeadroom, coordinate.y + dy + underside - floor);
			}
			return Navigation::Graph::Cell::MaximumHeadroom;
		}

		void _rebuildChunk(const spk::World::ChunkCoordinate &coordinate, spk::World::ChunkCollection<Chunk>::ChunkEntry &entry)
		{
			auto &graph = entry.chunk().navigation();
			graph.clear();
			const auto &volume = entry.chunk().volume();
			const auto origin = Chunk::chunkCoordinateToWorld(coordinate);
			for (unsigned z = 0; z < 16; ++z)
			{
				for (unsigned y = 0; y < 16; ++y)
				{
					for (unsigned x = 0; x < 16; ++x)
					{
						const Voxel cell{volume.atRaw({x, y, z})};
						if (cell.isAir())
						{
							continue;
						}
						const spk::Vector3Int c{static_cast<int>(origin.x + x), static_cast<int>(origin.y + y), static_cast<int>(origin.z + z)};
						const auto &surface = shape(cell.id()).surfaces(cell.horizontal(), cell.vertical()).top;
						if (!surface.center)
						{
							continue;
						}
						Navigation::Graph::Cell navigation;
						for (std::size_t i = 0; i < Cardinal4::Directions.size(); ++i)
						{
							navigation.heights[i] = surface.edges[i].value_or(Navigation::Graph::Cell::MissingSurface);
						}
						navigation.heights[Navigation::Graph::Cell::Center] = *surface.center;
						navigation.headroom = headroom(c, navigation);
						if (navigation.headroom >= Navigation::Graph::Cell::MinimumHeadroom)
						{
							graph.add(c, navigation);
						}
					}
				}
			}
		}

		void _rebuildColumn(const spk::World::ChunkCoordinate &changed)
		{
			for (auto &[coordinate, entry] : _chunks)
			{
				if (coordinate.x == changed.x && coordinate.z == changed.z)
				{
					_rebuildChunk(coordinate, entry);
				}
			}
		}

	public:
		struct Route
		{
			spk::Vector3Int from;
			spk::Vector3Int to;
			spk::Vector3 destination;
		};
		explicit World(const spk::Voxel::Definition::Registry &definitions, WorldConfiguration configuration = {}) :
			_configuration(configuration),
			_definitions(definitions),
			_generator(definitions, configuration),
			_requester(_generationWorkers, _generator)
		{
			_chunkEdition = _chunks.subscribeToChunkEdition([this](const spk::World::ChunkCoordinate &coordinate) {
				_rebuildColumn(coordinate);
			});
		}
		[[nodiscard]] const Navigation::Graph::Cell *navigationCell(const spk::Vector3Int &c) const
		{
			const Chunk *chunk = nullptr;
			const auto coordinate = Chunk::worldToChunkCoordinate(c);
			if (!_chunks.tryGet(coordinate, chunk))
			{
				return nullptr;
			}
			const auto upper = Chunk::worldToChunkCoordinate(c + spk::Vector3Int{0, static_cast<int>(Navigation::Graph::Cell::MaximumHeadroom), 0});
			if (Generator::contains(_configuration, upper) && !_chunks.contains(upper))
			{
				return nullptr;
			}
			return chunk->navigation().find(c);
		}
		const OccupancyRegistry &occupancy() const noexcept
		{
			return _occupancy;
		}
		const auto &configuration() const noexcept
		{
			return _configuration;
		}
		const auto &definitions() const noexcept
		{
			return _definitions;
		}
		auto &chunks() noexcept
		{
			return _chunks;
		}
		const auto &chunks() const noexcept
		{
			return _chunks;
		}

		[[nodiscard]] Voxel voxel(const spk::Vector3Int &c) const
		{
			const Chunk *chunk = nullptr;
			if (!_chunks.tryGet(Chunk::worldToChunkCoordinate(c), chunk))
			{
				return Voxel{};
			}
			return Voxel{chunk->volume().atRaw(spk::Vector3UInt(Chunk::worldToLocalCoordinate(c)))};
		}

		[[nodiscard]] spk::World::ChunkInterest interest() const
		{
			const auto radius = static_cast<int>(_configuration.loadRadius);
			return spk::World::ChunkInterest({radius, 1, radius});
		}

		StreamingSystem &attach(spk::EngineHeadless &engine)
		{
			if (_chunks.engine() != nullptr)
			{
				throw spk::Exception("World is already attached");
			}
			_chunks.attach(engine);
			try
			{
				return engine.addSystem<StreamingSystem>(_chunks, _requester);
			} catch (...)
			{
				_chunks.detach();
				throw;
			}
		}

		[[nodiscard]] bool isInterestLoaded(const spk::World::WorldObserver &observer) const
		{
			const auto center = Chunk::worldToChunkCoordinate(observer.worldPosition());
			for (const auto &coordinate : observer.interest().coordinates(center))
			{
				if (Generator::contains(_configuration, coordinate) && !_chunks.contains(coordinate))
				{
					return false;
				}
			}
			return true;
		}

		void waitForInterest(StreamingSystem &streaming, const spk::World::WorldObserver &observer, std::chrono::steady_clock::duration timeout = std::chrono::seconds(10))
		{
			const auto deadline = std::chrono::steady_clock::now() + timeout;
			spk::UpdateContext context{};
			do
			{
				streaming.updateState(context);
				if (isInterestLoaded(observer))
				{
					return;
				}
				std::this_thread::sleep_for(std::chrono::milliseconds(1));
			} while (std::chrono::steady_clock::now() < deadline);
			throw spk::Exception("Timed out waiting for world interest");
		}

		void rebuildNavigation()
		{
			for (auto &[coordinate, entry] : _chunks)
			{
				_rebuildChunk(coordinate, entry);
			}
		}

		[[nodiscard]] std::optional<spk::Vector3Int> surfaceAt(const spk::Vector3 &position, float requiredHeight = Navigation::Graph::Cell::MinimumHeadroom) const
		{
			if (!(requiredHeight > 0.f && requiredHeight <= Navigation::Graph::Cell::MaximumHeadroom))
			{
				return std::nullopt;
			}
			const int x = static_cast<int>(std::floor(position.x));
			const int y = static_cast<int>(std::floor(position.y));
			const int z = static_cast<int>(std::floor(position.z));
			for (int dy = -1; dy <= 1; ++dy)
			{
				const spk::Vector3Int coordinate{x, y + dy, z};
				if (const auto *candidate = navigationCell(coordinate); candidate && candidate->headroom >= requiredHeight && std::abs(coordinate.y + candidate->heights[Navigation::Graph::Cell::Center] - position.y) < .01f)
				{
					return coordinate;
				}
			}
			return std::nullopt;
		}
		[[nodiscard]] std::optional<Route> route(const spk::Vector3 &current, int dx, int dz, float requiredHeight = Navigation::Graph::Cell::MinimumHeadroom, OccupancyRegistry::EntityId entity = nullptr) const
		{
			if (std::abs(dx) + std::abs(dz) != 1)
			{
				return std::nullopt;
			}
			const auto from = surfaceAt(current, requiredHeight);
			if (!from)
			{
				return std::nullopt;
			}
			const auto &source = *navigationCell(*from);
			std::size_t direction = 0;
			while (Cardinal4::Directions[direction][0] != dx || Cardinal4::Directions[direction][1] != dz)
			{
				++direction;
			}
			std::optional<Route> best;
			for (int dy = -1; dy <= 1; ++dy)
			{
				const spk::Vector3Int target{from->x + dx, from->y + dy, from->z + dz};
				const auto *candidate = navigationCell(target);
				if (!candidate || candidate->headroom < requiredHeight || !_occupancy.available(target, entity) || !connected(*from, source, target, *candidate, direction))
				{
					continue;
				}
				const float height = target.y + candidate->heights[Navigation::Graph::Cell::Center];
				if (!best || std::abs(height - current.y) < std::abs(best->destination.y - current.y))
				{
					best = Route{*from, target, {target.x + .5f, height, target.z + .5f}};
				}
			}
			return best;
		}
		[[nodiscard]] std::optional<spk::Vector3> destination(const spk::Vector3 &current, int dx, int dz, float requiredHeight = Navigation::Graph::Cell::MinimumHeadroom) const
		{
			if (auto movement = route(current, dx, dz, requiredHeight))
			{
				return movement->destination;
			}
			return std::nullopt;
		}
	};
}
