#pragma once
#include <array>
#include <stdexcept>
#include <string_view>

namespace vlr
{
	struct VoxelAtlas
	{
		struct Sprite
		{
			std::string_view name;
		};
		// Columns and rows describe the layout, not the texture resolution.
		inline static constexpr std::array<Sprite, 9> Sprites{{{"A"}, {"B1"}, {"B2"}, {"C1"}, {"C2"}, {"C3"}, {"D1"}, {"D2"}, {"D3"}}};
		inline static constexpr std::array<std::string_view, 3> Materials{"grass", "stone", "wood"};
		// The full sheet reserves 100 cells. Only the defined materials and sprites
		// are populated; the unused rows and column remain available.
		static constexpr unsigned Columns = 10;
		static constexpr unsigned Rows = 10;
		static_assert(Sprites.size() <= Columns && Materials.size() <= Rows);

		static constexpr unsigned spriteSize(unsigned width, unsigned height)
		{
			if (width == 0 || height == 0 || width % Columns != 0 || height % Rows != 0 ||
				width / Columns != height / Rows || (width / Columns) % 2 != 0)
			{
				throw std::invalid_argument("Voxel atlas must contain a 10 by 10 grid of even-sized square sprites");
			}
			return width / Columns;
		}

		struct Binding
		{
			std::string_view shape;
			std::string_view slot;
			std::string_view sprite;
		};
		inline static constexpr std::array<Binding, 16> Bindings{{{"cube", "side", "A"}, {"cube", "top", "A"}, {"cube", "bottom", "A"}, {"slab", "profile", "B1"}, {"slab", "top", "B2"}, {"slab", "bottom", "B2"}, {"slope", "profile", "C1"}, {"slope", "top", "C2"}, {"slope", "side", "C3"}, {"slope", "bottom", "C3"}, {"stair", "profile", "D1"}, {"stair", "profileMirrored", "D2"}, {"stair", "top", "D3"}, {"stair", "riser", "D3"}, {"stair", "side", "A"}, {"stair", "bottom", "A"}}};
		static constexpr std::string_view spriteFor(std::string_view shape, std::string_view slot)
		{
			for (const auto &binding : Bindings)
			{
				if (binding.shape == shape && binding.slot == slot)
				{
					return binding.sprite;
				}
			}
			throw std::invalid_argument("No atlas sprite for shape slot");
		}
	};
}
