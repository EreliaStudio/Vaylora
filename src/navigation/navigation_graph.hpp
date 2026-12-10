#pragma once
#include <cstdint>
#include <unordered_map>
#include <vector>
#include "math/vector3.hpp"

namespace vlr {
struct NavigationCell {
    spk::Vector3Int coordinate{};
    float centerHeight=0.f;
    float clearance=0.f;
    std::vector<spk::Vector3Int> neighbors;
};
class NavigationGraph {
    // Spatial topology is immutable between terrain edits; dynamic occupancy lives elsewhere.
    std::unordered_map<std::uint64_t,NavigationCell> _cells;
public:
    [[nodiscard]] bool empty() const noexcept { return _cells.empty(); }
    [[nodiscard]] std::size_t size() const noexcept { return _cells.size(); }
    void clear() noexcept { _cells.clear(); }
};
}
