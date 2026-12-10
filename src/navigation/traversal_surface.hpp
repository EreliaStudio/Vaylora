#pragma once
#include <algorithm>
#include <cmath>
#include <optional>
#include "math/vector3.hpp"

namespace vlr {
// Temporary, deterministic navigation data for the flat traversal test scene.
// Cell coordinates refer to the centre of a horizontal 1x1 voxel footprint.
class TraversalSurface final {
public:
    static std::optional<float> height(int x,int z) {
        if(x < -16 || x >= 16 || z < -16 || z >= 16) return std::nullopt;
        // The wall occupies three complete voxels above the ground.
        if(x==14 && z>=3 && z<=12) return std::nullopt;
        if(z>=2 && z<=13) {
            const int step=std::min(z-2,13-z);
            if((x>=2 && x<=3)||(x>=6 && x<=7)) {
                return static_cast<float>(step)/2.f+1.f;
            }
            if(x>=10 && x<=11) {
                return static_cast<float>(step/2)+.5f;
            }
        }
        return 0.f;
    }
    static std::optional<spk::Vector3> destination(const spk::Vector3& current,int dx,int dz) {
        if(std::abs(dx)+std::abs(dz)!=1) return std::nullopt;
        const int x=static_cast<int>(std::floor(current.x));
        const int z=static_cast<int>(std::floor(current.z));
        const auto from=height(x,z);
        const auto to=height(x+dx,z+dz);
        if(!from || !to || std::abs(*to-*from)>1.f) return std::nullopt;
        return spk::Vector3{static_cast<float>(x+dx)+.5f,*to,static_cast<float>(z+dz)+.5f};
    }
};
}
