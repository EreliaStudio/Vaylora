#pragma once
#include "world/chunk_collection.hpp"
#include "world/occupancy_registry.hpp"
#include "world/vlr_generator.hpp"
#include "world/voxel.hpp"
#include <algorithm>
#include <cmath>
#include <map>
#include <optional>
#include <vector>

namespace vlr
{
	class MovementSystem;

	class World
	{
		friend class MovementSystem;
		WorldConfiguration _configuration;
		spk::Voxel::Definition::Registry _definitions;
		Generator _generator;
		spk::World::ChunkCollection<Chunk> _chunks;
		std::map<unsigned, Shape> _shapes;
		OccupancyRegistry _occupancy;
		std::optional<std::pair<int, int>> _loadedCenter;
		static int divide(int value) noexcept
		{
			return value >= 0 ? value / 16 : (value + 1) / 16 - 1;
		}
		static unsigned local(int value) noexcept
		{
			return static_cast<unsigned>(value - divide(value) * 16);
		}
		static spk::World::ChunkCoordinate chunkOf(const spk::Vector3Int &c)
		{
			return {divide(c.x), divide(c.y), divide(c.z)};
		}
		const NavigationCell *node(const spk::Vector3Int &c) const
		{
			const Chunk *chunk = nullptr;
			return _chunks.tryGet(chunkOf(c), chunk) ? chunk->navigation().find(c) : nullptr;
		}
		const Shape &shape(unsigned id)
		{
			auto it = _shapes.find(id);
			if (it == _shapes.end())
			{
				it = _shapes.try_emplace(id, _definitions.at(id).shape()).first;
			}
			return it->second;
		}
		static bool connected(const NavigationCell &a, const NavigationCell &b, std::size_t direction)
		{
			const auto &from = a.surface.edges[direction];
			const auto &to = b.surface.edges[Cardinal4::opposite(direction)];
			if (!from || !to)
			{
				return false;
			}
			constexpr float MaximumStep = .5001f;
			return std::abs((a.coordinate.y + *from) - (b.coordinate.y + *to)) <= MaximumStep &&
				   std::abs(a.centerHeight - b.centerHeight) <= 1.0001f;
		}

	public:
		struct Route
		{
			spk::Vector3Int from, to;
			spk::Vector3 destination;
			float edgeHeight;
		};
		explicit World(const spk::Voxel::Definition::Registry &definitions, WorldConfiguration configuration = {}) :
			_configuration(configuration),
			_definitions(definitions),
			_generator(definitions, configuration)
		{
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
			if (!_chunks.tryGet(chunkOf(c), chunk))
			{
				return Voxel{};
			}
			return Voxel{chunk->volume().atRaw({local(c.x), local(c.y), local(c.z)})};
		}

		// Only the nearby chunk window is generated. The world size does not dictate memory usage.
		bool loadAround(int x, int z)
		{
			const int cx = divide(x), cz = divide(z), radius = static_cast<int>(_configuration.loadRadius);
			const std::pair center{cx, cz};
			if (_loadedCenter && *_loadedCenter == center)
			{
				return false;
			}
			bool changed = false;
			std::vector<spk::World::ChunkCoordinate> obsolete;
			for (const auto &[coordinate, entry] : _chunks)
			{
				if (std::abs(coordinate.x - cx) > radius || std::abs(coordinate.z - cz) > radius)
				{
					obsolete.push_back(coordinate);
				}
			}
			for (const auto &coordinate : obsolete)
			{
				changed = _chunks.removeChunk(coordinate) || changed;
			}
			for (int dz = -radius; dz <= radius; ++dz)
			{
				for (int dx = -radius; dx <= radius; ++dx)
				{
					for (int y = -1; y <= 0; ++y)
					{
						const spk::World::ChunkCoordinate coordinate{cx + dx, y, cz + dz};
						if (_chunks.contains(coordinate))
						{
							continue;
						}
						if (auto chunk = _generator.generate(coordinate))
						{
							_chunks.addChunk(coordinate, std::move(*chunk));
							changed = true;
						}
					}
				}
			}
			if (changed)
			{
				rebuildNavigation();
			}
			_loadedCenter = center;
			return changed;
		}

		// Rebuild topology after chunk replacement, loading or unloading.
		void rebuildNavigation()
		{
			for (auto &[coordinate, entry] : _chunks)
			{
				auto &graph = entry.chunk().navigation();
				graph.clear();
				const auto &volume = entry.chunk().volume();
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
							const spk::Vector3Int c{coordinate.x * 16 + int(x), coordinate.y * 16 + int(y), coordinate.z * 16 + int(z)};
							// Conservative two-voxel character clearance.
							if (!voxel({c.x, c.y + 1, c.z}).isAir() || !voxel({c.x, c.y + 2, c.z}).isAir())
							{
								continue;
							}
							const auto &surface = shape(cell.id()).surfaces(cell.horizontal(), cell.vertical()).top;
							if (!surface.center)
							{
								continue;
							}
							graph.add({c, c.y + *surface.center, 2.f, surface, {}});
						}
					}
				}
			}
			for (auto &[coordinate, entry] : _chunks)
			{
				for (auto &[key, cell] : entry.chunk().navigation().cells())
				{
					for (std::size_t direction = 0; direction < Cardinal4::Directions.size(); ++direction)
					{
						const auto &d = Cardinal4::Directions[direction];
						for (int dy = -1; dy <= 1; ++dy)
						{
							const spk::Vector3Int target{cell.coordinate.x + d[0], cell.coordinate.y + dy, cell.coordinate.z + d[1]};
							if (const auto *other = node(target); other && connected(cell, *other, direction))
							{
								cell.neighbors.push_back(target);
							}
						}
					}
				}
			}
		}

		[[nodiscard]] const NavigationCell *surfaceAt(const spk::Vector3 &position) const
		{
			const int x = static_cast<int>(std::floor(position.x)), y = static_cast<int>(std::floor(position.y)), z = static_cast<int>(std::floor(position.z));
			for (int dy = -1; dy <= 1; ++dy)
			{
				if (const auto *candidate = node({x, y + dy, z}); candidate && std::abs(candidate->centerHeight - position.y) < .01f)
				{
					return candidate;
				}
			}
			return nullptr;
		}
		[[nodiscard]] std::optional<Route> route(const spk::Vector3 &current, int dx, int dz, OccupancyRegistry::EntityId entity = nullptr) const
		{
			if (std::abs(dx) + std::abs(dz) != 1)
			{
				return std::nullopt;
			}
			const auto *from = surfaceAt(current);
			if (!from)
			{
				return std::nullopt;
			}
			const NavigationCell *best = nullptr;
			for (const auto &coordinate : from->neighbors)
			{
				if (coordinate.x == from->coordinate.x + dx && coordinate.z == from->coordinate.z + dz && _occupancy.available(coordinate, entity))
				{
					if (const auto *candidate = node(coordinate); candidate &&
																  (!best || std::abs(candidate->centerHeight - current.y) < std::abs(best->centerHeight - current.y)))
					{
						best = candidate;
					}
				}
			}
			if (!best)
			{
				return std::nullopt;
			}
			const std::size_t direction = dz < 0 ? 0 : dx > 0 ? 1
												   : dz > 0	  ? 2
															  : 3;
			const float edge = std::max(from->coordinate.y + *from->surface.edges[direction], best->coordinate.y + *best->surface.edges[Cardinal4::opposite(direction)]);
			return Route{from->coordinate, best->coordinate, {best->coordinate.x + .5f, best->centerHeight, best->coordinate.z + .5f}, edge};
		}
		[[nodiscard]] std::optional<spk::Vector3> destination(const spk::Vector3 &current, int dx, int dz) const
		{
			if (auto movement = route(current, dx, dz))
			{
				return movement->destination;
			}
			return std::nullopt;
		}
	};
}
