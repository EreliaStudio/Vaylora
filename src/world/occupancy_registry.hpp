#pragma once
#include "math/vector3.hpp"
#include <map>

namespace spk
{
	class Entity3D;
}

namespace vlr
{
	class OccupancyRegistry
	{
		std::map<spk::Vector3Int, const spk::Entity3D *> _occupants;

	public:
		using EntityId = const spk::Entity3D *;
		[[nodiscard]] bool available(const spk::Vector3Int &cell, EntityId entity = nullptr) const
		{
			const auto it = _occupants.find(cell);
			return it == _occupants.end() || it->second == entity;
		}
		[[nodiscard]] EntityId occupant(const spk::Vector3Int &cell) const
		{
			const auto it = _occupants.find(cell);
			return it == _occupants.end() ? nullptr : it->second;
		}
		bool reserve(const spk::Vector3Int &cell, EntityId entity)
		{
			if (entity == nullptr || !available(cell, entity))
			{
				return false;
			}
			_occupants.insert_or_assign(cell, entity);
			return true;
		}
		void release(const spk::Vector3Int &cell, EntityId entity)
		{
			const auto it = _occupants.find(cell);
			if (it != _occupants.end() && it->second == entity)
			{
				_occupants.erase(it);
			}
		}
		bool relocate(const spk::Vector3Int &cell, EntityId entity)
		{
			if (!reserve(cell, entity))
			{
				return false;
			}
			for (auto it = _occupants.begin(); it != _occupants.end();)
			{
				if (it->second == entity && it->first != cell)
				{
					it = _occupants.erase(it);
				}
				else
				{
					++it;
				}
			}
			return true;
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
