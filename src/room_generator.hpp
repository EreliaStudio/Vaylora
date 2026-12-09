#pragma once
#include "world/generator.hpp"
#include "world/voxel/chunk.hpp"

namespace vaylora {
using Chunk = spk::World::Voxel::Chunk<16,16,16>;
struct RoomData { void flush() {} };
class RoomGenerator final : public spk::World::Generator<Chunk, RoomData> {
    spk::Voxel::Definition::Registry _definitions;
protected:
    bool _prepareGenerationData(const spk::World::ChunkCoordinate &c, RoomData &) override {
        return c.x >= -1 && c.x <= 0 && c.z >= -1 && c.z <= 0 && c.y >= -1 && c.y <= 0;
    }
    Chunk _instantiateChunk(const spk::World::ChunkCoordinate &c, RoomData &) override {
        spk::Voxel::Volume::Builder volume({16,16,16});
        volume.bind(_definitions);
        for (unsigned z=0; z<16; ++z)
            for (unsigned y=0; y<16; ++y)
                for (unsigned x=0; x<16; ++x) {
                    const int wx=c.x*16+int(x), wy=c.y*16+int(y), wz=c.z*16+int(z);
                    if (wx < -10 || wx >= 10 || wz < -10 || wz >= 10) continue;
                    if (wy == -1 || (wx >= -2 && wx < 2 && wz == -3 && wy >= 0 && wy < 3))
                        volume.set({x,y,z},1);
                }
        Chunk chunk;
        chunk.setVolume(volume.build());
        return chunk;
    }
public:
    explicit RoomGenerator(const spk::Voxel::Definition::Registry &definitions) : _definitions(definitions) {}
};
}
