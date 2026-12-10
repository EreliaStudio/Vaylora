#pragma once
#include <array>
#include <cstddef>

namespace vlr::Navigation
{
	struct Cell
	{
		static constexpr std::size_t Center = 4;
		static constexpr float MissingSurface = -1.f;
		static constexpr float MinimumHeadroom = 1.f;
		static constexpr float MaximumHeadroom = 10.f;

		// Local heights: north, east, south, west, center.
		std::array<float, 5> heights{MissingSurface, MissingSurface, MissingSurface, MissingSurface, MissingSurface};
		float headroom = 0.f;
	};
}
