#pragma once
#include "voxel/packed_cell.hpp"
#include "world/shape.hpp"

namespace vlr
{
	class Voxel
	{
		spk::Voxel::PackedCell::Storage _packed{};

	public:
		explicit Voxel(spk::Voxel::PackedCell::Storage packed = 0) :
			_packed(packed)
		{
		}
		[[nodiscard]] unsigned id() const noexcept
		{
			return spk::Voxel::PackedCell::definitionId(_packed);
		}
		[[nodiscard]] bool isAir() const noexcept
		{
			return id() == 0;
		}
		[[nodiscard]] Shape::Horizontal horizontal() const noexcept
		{
			return spk::Voxel::PackedCell::horizontal(_packed);
		}
		[[nodiscard]] Shape::Vertical vertical() const noexcept
		{
			return spk::Voxel::PackedCell::vertical(_packed);
		}
	};
}
