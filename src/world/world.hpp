#pragma once
#include "world/chunk_collection.hpp"
#include "world/occupancy_registry.hpp"
#include "world/shape.hpp"
#include "world/vlr_generator.hpp"
#include "world/voxel.hpp"
#include <algorithm>
#include <cmath>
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
		friend class Movement::System;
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

		// Conservatively measure from the highest sampled floor to the lowest
		// sampled underside of the first overhead solid voxel.
		float headroom(const spk::Vector3Int &coordinate, const Navigation::Graph::Cell &cell)
		{
			const float floor = coordinate.y + *std::max_element(cell.heights.begin(), cell.heights.end());
			for (int dy = 1; dy <= static_cast<int>(Navigation::Graph::Cell::MaximumHeadroom); ++dy)
			{
				const auto overhead = voxel({coordinate.x, coordinate.y + dy, coordinate.z});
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
			_generator(definitions, configuration)
		{
		}
		[[nodiscard]] const Navigation::Graph::Cell *navigationCell(const spk::Vector3Int &c) const
		{
			const Chunk *chunk = nullptr;
			return _chunks.tryGet(chunkOf(c), chunk) ? chunk->navigation().find(c) : nullptr;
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
			const int cx = divide(x);
			const int cz = divide(z);
			const int radius = static_cast<int>(_configuration.loadRadius);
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
