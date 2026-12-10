#pragma once
#include "world/generator.hpp"
#include "world/vlr_chunk.hpp"
#include "voxel/definition.hpp"
#include "voxel/volume.hpp"

namespace vlr {
struct VLRGenerationData { void flush() noexcept {} };
class VLRGenerator final : public spk::World::Generator<VLRChunk,VLRGenerationData> {
    spk::Voxel::Definition::Registry _definitions;
protected:
    bool _prepareGenerationData(const spk::World::ChunkCoordinate& c,VLRGenerationData&) override {
        // Minimal test plane: a single chunk layer, with ground at world Y=-1.
        return (c.y==-1 || c.y==0) && c.x>=-1 && c.x<=0 && c.z>=-1 && c.z<=0;
    }
    VLRChunk _instantiateChunk(const spk::World::ChunkCoordinate& c,VLRGenerationData&) override {
        spk::Voxel::Volume::Builder volume({16,16,16});
        volume.bind(_definitions);
        for(unsigned z=0;z<16;++z)
            for(unsigned x=0;x<16;++x) {
                if(c.y==-1) {
                    volume.set({x,15,z},1);
                    continue;
                }
                if(c.x!=0 || c.z!=0) continue;
                // Three separate test lanes, each ascending then descending.
                // The ramp and stair shapes are oriented toward increasing Z.
                const bool onLane = z>=2 && z<=13;
                const unsigned step = onLane ? (z<=7 ? z-2 : 13-z) : 0;
                const auto orientation=spk::Voxel::Shape::HorizontalOrientation::ZPositive;
                // Impassable test wall, away from the three traversal lanes.
                if(x==14 && z>=3 && z<=12) {
                    for(unsigned y=0;y<3;++y) volume.set({x,y,z},2);
                    continue;
                }
                if(!onLane) continue;
                if(x>=2 && x<=3 && step>=1) {
                    // Stairs: solid risers with a stair-shaped transition on top.
                    for(unsigned y=0;y<step/2;++y) volume.set({x,y,z},2);
                    volume.set({x,step/2,z},4,orientation);
                } else if(x>=6 && x<=7 && step>=1) {
                    for(unsigned y=0;y<step/2;++y) volume.set({x,y,z},2);
                    volume.set({x,step/2,z},3,orientation);
                } else if(x>=10 && x<=11 && step>=1) {
                    for(unsigned y=0;y<step/2;++y) volume.set({x,y,z},2);
                    volume.set({x,step/2,z},5,orientation);
                }
            }
        VLRChunk chunk;
        chunk.setVolume(volume.build());
        return chunk;
    }
public:
    explicit VLRGenerator(const spk::Voxel::Definition::Registry& definitions):_definitions(definitions){}
};
}
