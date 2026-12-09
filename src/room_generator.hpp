#pragma once
#include "world/generator.hpp"
#include "world/voxel/chunk.hpp"

namespace vlr {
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
                    unsigned id = 0;
                    auto orientation = spk::Voxel::Shape::HorizontalOrientation::XPositive;
                    if (wy == -1) id = 1;
                    else if (wx >= -2 && wx < 2 && wz == -3 && wy >= 0 && wy < 3) id = 2;
                    else if (wx >= -7 && wx <= -5) {
                        if (wz == -1 && wy == 0) id = 4;
                        if (wz == -2 && wy == 0) id = 2;
                        if (wz == -2 && wy == 1) id = 4;
                        if (wz >= -6 && wz <= -3 && wy >= 0 && wy < 2) id = 2;
                        orientation = spk::Voxel::Shape::HorizontalOrientation::ZNegative;
                    }
                    else if (wx >= 5 && wx <= 7) {
                        if (wz == -1 && wy == 0) id = 3;
                        if (wz == -2 && wy == 0) id = 2;
                        if (wz == -2 && wy == 1) id = 3;
                        if (wz >= -6 && wz <= -3 && wy >= 0 && wy < 2) id = 2;
                        orientation = spk::Voxel::Shape::HorizontalOrientation::ZNegative;
                    }
                    else if (wx >= -2 && wx <= 1 && wz == 2 && wy == 0) id = 5;
                    if (id) volume.set({x,y,z},id,orientation);
                }
        Chunk chunk;
        chunk.setVolume(volume.build());
        return chunk;
    }
public:
    explicit RoomGenerator(const spk::Voxel::Definition::Registry &definitions) : _definitions(definitions) {}
};
}
