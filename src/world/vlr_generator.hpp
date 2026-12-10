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
        return c.y==-1 && c.x>=-1 && c.x<=0 && c.z>=-1 && c.z<=0;
    }
    VLRChunk _instantiateChunk(const spk::World::ChunkCoordinate& c,VLRGenerationData&) override {
        spk::Voxel::Volume::Builder volume({16,16,16});
        volume.bind(_definitions);
        for(unsigned z=0;z<16;++z)
            for(unsigned x=0;x<16;++x)
                volume.set({x,15,z},1);
        VLRChunk chunk;
        chunk.setVolume(volume.build());
        return chunk;
    }
public:
    explicit VLRGenerator(const spk::Voxel::Definition::Registry& definitions):_definitions(definitions){}
};
}
