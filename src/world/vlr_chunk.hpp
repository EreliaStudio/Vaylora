#pragma once
#include "world/voxel/chunk.hpp"
#include "../navigation/navigation_graph.hpp"

namespace vlr {
class Chunk : public spk::World::Voxel::Chunk<16,16,16> {
    NavigationGraph _navigation;
public:
    [[nodiscard]] NavigationGraph& navigation() noexcept { return _navigation; }
    [[nodiscard]] const NavigationGraph& navigation() const noexcept { return _navigation; }
};
using VLRChunk=Chunk;
}
