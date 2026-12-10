#pragma once
#include "math/vector3.hpp"
#include "navigation/cell.hpp"
#include <map>
#include <tuple>

namespace vlr::Navigation
{
	class Graph
	{
		using Key = std::tuple<int, int, int>;
		std::map<Key, Cell> _cells;
		static Key key(const spk::Vector3Int &c)
		{
			return {c.x, c.y, c.z};
		}

	public:
		[[nodiscard]] bool empty() const noexcept
		{
			return _cells.empty();
		}
		[[nodiscard]] std::size_t size() const noexcept
		{
			return _cells.size();
		}
		void clear() noexcept
		{
			_cells.clear();
		}
		void add(const spk::Vector3Int &coordinate, const Cell &cell)
		{
			_cells.insert_or_assign(key(coordinate), cell);
		}
		[[nodiscard]] const Cell *find(const spk::Vector3Int &coordinate) const
		{
			const auto it = _cells.find(key(coordinate));
			return it == _cells.end() ? nullptr : &it->second;
		}
	};
}
