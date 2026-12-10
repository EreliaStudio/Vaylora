#pragma once
#include <array>
#include <string_view>

namespace vlr {
struct VoxelAtlas {
    struct Sprite {
        std::string_view slot;
        unsigned x,y,width,height;
    };
    static constexpr unsigned Width=144, RowHeight=16, Height=48;
    // Image coordinates are top-left based. Adjacent sprites have no gutters.
    inline static constexpr std::array<Sprite,10> Sprites{{
        {"A",   0,0,16,16},
        {"B1", 16,8,16, 8},
        {"B2", 32,0,16,16},
        {"C1", 48,0,16,16},
        {"C2", 64,0,16,16},
        {"C3", 80,0,16,16},
        {"D1", 96,0,16,16},
        {"D2",112,0,16,16},
        {"D3",128,0,16, 8},
        {"D4",128,8,16, 8}
    }};
    inline static constexpr std::array<std::string_view,3> Materials{"grass","stone","wood"};
};
}
