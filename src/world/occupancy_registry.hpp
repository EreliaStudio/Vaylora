#pragma once
#include "math/vector3.hpp"
#include <cstdint>
#include <map>
#include <tuple>

namespace vlr
{
	class OccupancyRegistry
	{
		using Key = std::tuple<int, int, int>;
		std::map<Key, std::uint64_t> _occupants;
		static Key key(const spk::Vector3Int &cell)
		{
			return {cell.x, cell.y, cell.z};
		}

	public:
		using EntityId = std::uint64_t;
		[[nodiscard]] bool available(const spk::Vector3Int &cell, EntityId entity = 0) const
		{
			const auto it = _occupants.find(key(cell));
			return it == _occupants.end() || it->second == entity;
		}
		bool reserve(const spk::Vector3Int &cell, EntityId entity)
		{
			if (entity == 0 || !available(cell, entity))
			{
				return false;
			}
			_occupants.insert_or_assign(key(cell), entity);
			return true;
		}
		void release(const spk::Vector3Int &cell, EntityId entity)
		{
			const auto it = _occupants.find(key(cell));
			if (it != _occupants.end() && it->second == entity)
			{
				_occupants.erase(it);
			}
		}
		void releaseAll(EntityId entity)
		{
			for (auto it = _occupants.begin(); it != _occupants.end();)
			{
				if (it->second == entity)
				{
					it = _occupants.erase(it);
				}
				else
				{
					++it;
				}
			}
		}
	};
}
