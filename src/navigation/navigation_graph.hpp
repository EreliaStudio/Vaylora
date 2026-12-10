#pragma once
#include "../world/shape.hpp"
#include "math/vector3.hpp"
#include <map>
#include <optional>
#include <tuple>
#include <utility>
#include <vector>

namespace vlr
{
	struct NavigationCell
	{
		spk::Vector3Int coordinate{}; // World coordinate of the supporting voxel.
		float centerHeight = 0.f;
		float clearance = 2.f;
		Cardinal4 surface;
		std::vector<spk::Vector3Int> neighbors;
	};
	class NavigationGraph
	{
		using Key = std::tuple<int, int, int>;
		std::map<Key, NavigationCell> _cells;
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
		void add(NavigationCell cell)
		{
			_cells.insert_or_assign(key(cell.coordinate), std::move(cell));
		}
		[[nodiscard]] const NavigationCell *find(const spk::Vector3Int &coordinate) const
		{
			const auto it = _cells.find(key(coordinate));
			return it == _cells.end() ? nullptr : &it->second;
		}
		auto &cells() noexcept
		{
			return _cells;
		}
		const auto &cells() const noexcept
		{
			return _cells;
		}
	};
}
