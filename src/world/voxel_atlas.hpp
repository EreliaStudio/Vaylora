#pragma once
#include <array>
#include <string_view>
#include <stdexcept>

namespace vlr {
struct VoxelAtlas {
    struct Sprite {
        std::string_view name;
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
    struct Binding { std::string_view shape,slot,sprite; };
    inline static constexpr std::array<Binding,16> Bindings{{
        {"cube","side","A"}, {"cube","top","A"}, {"cube","bottom","A"},
        {"slab","profile","B1"}, {"slab","top","B2"}, {"slab","bottom","B2"},
        {"slope","profile","C1"}, {"slope","top","C2"}, {"slope","side","C3"}, {"slope","bottom","C3"},
        {"stair","profile","D1"}, {"stair","profileMirrored","D2"}, {"stair","top","D3"},
        {"stair","riser","D4"}, {"stair","side","A"}, {"stair","bottom","A"}
    }};
    static constexpr std::string_view spriteFor(std::string_view shape,std::string_view slot) {
        for(const auto& binding:Bindings)
            if(binding.shape==shape && binding.slot==slot) return binding.sprite;
        throw std::invalid_argument("No atlas sprite for shape slot");
    }
    inline static constexpr std::array<std::string_view,3> Materials{"grass","stone","wood"};
};
}
