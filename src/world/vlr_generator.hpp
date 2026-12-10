#pragma once
#include <algorithm>
#include <cstdint>
#include "world/generator.hpp"
#include "world/vlr_chunk.hpp"
#include "world/world_configuration.hpp"
#include "world/shape.hpp"
#include "voxel/definition.hpp"
#include "voxel/volume.hpp"

namespace vlr {
struct VLRGenerationData { void flush() noexcept {} };

// Minimal deterministic generation passes; procedural world passes are separate work.
class GenerationPass {
public:
    virtual ~GenerationPass()=default;
    virtual void apply(const spk::World::ChunkCoordinate& coordinate,
                       const WorldConfiguration& config,spk::Voxel::Volume::Builder& volume) const=0;
};
class FlatGroundPass final : public GenerationPass {
public:
    void apply(const spk::World::ChunkCoordinate& c,const WorldConfiguration& config,
               spk::Voxel::Volume::Builder& volume) const override {
        if(c.y!=-1) return;
        for(unsigned z=0;z<16;++z)
            for(unsigned x=0;x<16;++x)
                if(c.x*16+int(x)<static_cast<int>(config.size.x) &&
                   c.z*16+int(z)<static_cast<int>(config.size.y))
                    volume.set({x,15,z},1);
    }
};
class ShowcasePass final : public GenerationPass {
public:
    void apply(const spk::World::ChunkCoordinate& c,const WorldConfiguration& config,
               spk::Voxel::Volume::Builder& volume) const override {
        if(!config.flatShowcase || c.y!=0 || c.x!=0 || c.z!=0) return;
        for(unsigned z=0;z<16 && z<config.size.y;++z)
            for(unsigned x=0;x<16 && x<config.size.x;++x) {
                if(x==14 && z>=3 && z<=12) {
                    for(unsigned y=0;y<3 && int(y)<=config.maxY;++y) volume.set({x,y,z},2);
                    continue;
                }
                if(z<3 || z>12) continue;
                const bool ascending=z<=7;
                const unsigned base=ascending?z-3:12-z;
                const auto orientation=ascending?Shape::Horizontal::ZPositive:Shape::Horizontal::ZNegative;
                if((x>=2 && x<=3)||(x>=6 && x<=7)) {
                    for(unsigned y=0;y<base && int(y)<=config.maxY;++y) volume.set({x,y,z},2);
                    if(int(base)<=config.maxY) volume.set({x,base,z},x<=3?4:3,orientation);
                } else if(x>=10 && x<=11) {
                    const unsigned halfHeight=base+1;
                    for(unsigned y=0;y<halfHeight/2 && int(y)<=config.maxY;++y) volume.set({x,y,z},2);
                    if(halfHeight%2 && int(halfHeight/2)<=config.maxY) volume.set({x,halfHeight/2,z},5);
                }
            }
    }
};
class Generator final : public spk::World::Generator<Chunk,VLRGenerationData> {
    spk::Voxel::Definition::Registry _definitions;
    WorldConfiguration _config;
protected:
    bool _prepareGenerationData(const spk::World::ChunkCoordinate& c,VLRGenerationData&) override {
        return (c.y==-1 || c.y==0) && c.x>=0 && c.z>=0 &&
               static_cast<std::int64_t>(c.x)*16<_config.size.x &&
               static_cast<std::int64_t>(c.z)*16<_config.size.y;
    }
    Chunk _instantiateChunk(const spk::World::ChunkCoordinate& c,VLRGenerationData&) override {
        spk::Voxel::Volume::Builder volume({16,16,16});
        volume.bind(_definitions);
        FlatGroundPass{}.apply(c,_config,volume);
        ShowcasePass{}.apply(c,_config,volume);
        Chunk chunk;
        chunk.setVolume(volume.build());
        return chunk;
    }
public:
    explicit Generator(const spk::Voxel::Definition::Registry& definitions,WorldConfiguration config={}):
        _definitions(definitions),_config(config){}
};
using VLRGenerator=Generator;
}
