#pragma once
#include <array>
#include <string_view>
#include <stdexcept>

namespace vlr {
struct VoxelAtlas {
    struct Sprite {
        std::string_view name;
    };
    // Columns and rows describe the layout, not the texture resolution.
    inline static constexpr std::array<Sprite,9> Sprites{{
        {"A"}, {"B1"}, {"B2"}, {"C1"}, {"C2"}, {"C3"}, {"D1"}, {"D2"}, {"D3"}
    }};
    inline static constexpr std::array<std::string_view,3> Materials{"grass","stone","wood"};
    static constexpr unsigned Columns=static_cast<unsigned>(Sprites.size());
    static constexpr unsigned Rows=static_cast<unsigned>(Materials.size());

    struct PixelSection { unsigned x,y,size; };

    static constexpr unsigned spriteSize(unsigned width,unsigned height) {
        if(width==0 || height==0 || width%Columns!=0 || height%Rows!=0 ||
           width/Columns!=height/Rows || (width/Columns)%2!=0)
            throw std::invalid_argument("Voxel atlas must contain a 9 by 3 grid of even-sized square sprites");
        return width/Columns;
    }

    static constexpr PixelSection section(unsigned width,unsigned height,unsigned column,unsigned row) {
        const auto size=spriteSize(width,height);
        if(column>=Columns || row>=Rows)
            throw std::out_of_range("Voxel atlas sprite index out of range");
        return {column*size,row*size,size};
    }
    struct Binding { std::string_view shape,slot,sprite; };
    inline static constexpr std::array<Binding,16> Bindings{{
        {"cube","side","A"}, {"cube","top","A"}, {"cube","bottom","A"},
        {"slab","profile","B1"}, {"slab","top","B2"}, {"slab","bottom","B2"},
        {"slope","profile","C1"}, {"slope","top","C2"}, {"slope","side","C3"}, {"slope","bottom","C3"},
        {"stair","profile","D1"}, {"stair","profileMirrored","D2"}, {"stair","top","D3"},
        {"stair","riser","D3"}, {"stair","side","A"}, {"stair","bottom","A"}
    }};
    static constexpr std::string_view spriteFor(std::string_view shape,std::string_view slot) {
        for(const auto& binding:Bindings)
            if(binding.shape==shape && binding.slot==slot) return binding.sprite;
        throw std::invalid_argument("No atlas sprite for shape slot");
    }
};
}
