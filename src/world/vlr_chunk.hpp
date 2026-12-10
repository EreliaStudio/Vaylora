#pragma once
#include "navigation/graph.hpp"
#include "world/voxel/chunk.hpp"

namespace vlr
{
	class Chunk : public spk::World::Voxel::Chunk<16, 16, 16>
	{
		Navigation::Graph _navigation;

	public:
		[[nodiscard]] Navigation::Graph &navigation() noexcept
		{
			return _navigation;
		}
		[[nodiscard]] const Navigation::Graph &navigation() const noexcept
		{
			return _navigation;
		}
	};
	using VLRChunk = Chunk;
}
