#include <gtest/gtest.h>
#include "world/world.hpp"
#include "container/json/object.hpp"

namespace {
spk::Voxel::Definition::Registry definitions() {
    spk::Voxel::Definition::Registry::Builder registry;
    const auto add=[&](unsigned id,const char* name) {
        spk::Voxel::Shape::Builder builder;
        builder.addFromJSON(spk::JSON::Value::loadFromFile(std::filesystem::path(VLR_TEST_ASSETS)/(std::string(name)+".json")));
        const auto shape=builder.build();
        spk::Voxel::Definition::SlotMapping slots;
        for(const auto& slot:shape.slots()) slots.emplace(slot.name,spk::Voxel::Definition::Slot{"test",1.f});
        registry.add(id,spk::Voxel::Definition(shape,std::move(slots)));
    };
    add(1,"cube");add(2,"cube");add(3,"slope");add(4,"stair");add(5,"slab");
    return registry.build();
}
}
TEST(World, FlatTerrainAndCrossChunkNavigation) {
    vlr::WorldConfiguration config;
    config.flatShowcase=false;
    config.size={32,32};
    vlr::World world(definitions(),config);
    ASSERT_TRUE(world.loadAround(0,0));
    EXPECT_EQ(world.voxel({15,-1,0}).id(),1u);
    EXPECT_EQ(world.voxel({16,-1,0}).id(),1u);
    auto target=world.destination({15.5f,0,.5f},1,0);
    ASSERT_TRUE(target);
    EXPECT_FLOAT_EQ(target->x,16.5f);
    EXPECT_FLOAT_EQ(target->y,0.f);
    EXPECT_FALSE(world.destination({.5f,0,.5f},-1,0));
    EXPECT_FALSE(world.destination({.5f,0,.5f},1,1));
    EXPECT_FALSE(world.destination({31.5f,0,.5f},1,0));
}
TEST(World, NavigationReflectsActualVoxelEdits) {
    vlr::WorldConfiguration config;
    config.flatShowcase=false;
    vlr::World world(definitions(),config);
    world.loadAround(0,0);
    auto& chunk=world.chunks().at({0,-1,0});
    spk::Voxel::Volume::Builder volume({16,16,16});
    volume.load(chunk.volume());
    volume.erase({1,15,0});
    chunk.setVolume(volume.build());
    world.rebuildNavigation();
    EXPECT_FALSE(world.destination({.5f,0,.5f},1,0));
}
TEST(World, ShowcaseWallRejectsAndSlabAllows) {
    vlr::World world(definitions());
    world.loadAround(0,0);
    EXPECT_EQ(world.voxel({14,2,6}).id(),2u);
    EXPECT_FALSE(world.destination({13.5f,0,6.5f},1,0));
    const auto slab=world.destination({10.5f,0,2.5f},0,1);
    ASSERT_TRUE(slab);
    EXPECT_FLOAT_EQ(slab->y,.5f);
}
TEST(Shape, SlabCachedTopAndBottom) {
    const auto defs=definitions();
    const vlr::Shape slab(defs.at(5).shape());
    const auto& top=slab.surfaces(vlr::Shape::Horizontal::XPositive,vlr::Shape::Vertical::YPositive);
    ASSERT_TRUE(top.top.center);
    ASSERT_TRUE(top.bottom.center);
    EXPECT_FLOAT_EQ(*top.top.center,.5f);
    EXPECT_FLOAT_EQ(*top.bottom.center,0.f);
    const auto& flipped=slab.surfaces(vlr::Shape::Horizontal::ZPositive,vlr::Shape::Vertical::YNegative);
    ASSERT_TRUE(flipped.top.center);
    EXPECT_FLOAT_EQ(*flipped.top.center,1.f);
}

TEST(World, OccupancyRejectsReservedDestination) {
    vlr::WorldConfiguration config;
    config.flatShowcase=false;
    vlr::World world(definitions(),config);
    world.loadAround(0,0);
    ASSERT_TRUE(world.occupancy().reserve({1,-1,0},2));
    EXPECT_FALSE(world.route({.5f,0,.5f},1,0,1));
    EXPECT_FALSE(world.occupancy().reserve({1,-1,0},1));
    world.occupancy().release({1,-1,0},2);
    EXPECT_TRUE(world.route({.5f,0,.5f},1,0,1));
}
TEST(World, StreamsAroundChunkBoundaries) {
    vlr::WorldConfiguration config;
    config.flatShowcase=false;
    vlr::World world(definitions(),config);
    ASSERT_TRUE(world.loadAround(0,0));
    EXPECT_FALSE(world.loadAround(1,1));
    ASSERT_TRUE(world.loadAround(64,0));
    EXPECT_FALSE(world.chunks().contains({0,-1,0}));
    EXPECT_TRUE(world.chunks().contains({4,-1,0}));
    EXPECT_TRUE(world.destination({64.5f,0,.5f},1,0));
}
TEST(World, AscendsSlopeAndReturnsThroughRealGeometry) {
    vlr::World world(definitions());
    world.loadAround(0,0);
    spk::Vector3 position{6.5f,0,2.5f};
    for(int z=3;z<=12;++z) {
        auto target=world.destination(position,0,1);
        ASSERT_TRUE(target) << "z=" << z;
        position=*target;
    }
    EXPECT_FLOAT_EQ(position.y,.5f);
    auto flat=world.destination(position,0,1);
    ASSERT_TRUE(flat);
    EXPECT_FLOAT_EQ(flat->y,0.f);
}

TEST(World, AscendsStairsAndSlabsFromActualVoxels) {
    vlr::World world(definitions());
    world.loadAround(0,0);
    for(const float x:{2.5f,10.5f}) {
        spk::Vector3 position{x,0,2.5f};
        for(int z=3;z<=12;++z) {
            const auto target=world.destination(position,0,1);
            ASSERT_TRUE(target) << "x=" << x << " z=" << z;
            position=*target;
        }
        EXPECT_FLOAT_EQ(position.y,x==2.5f?1.f:.5f);
        const auto flat=world.destination(position,0,1);
        ASSERT_TRUE(flat);
        EXPECT_FLOAT_EQ(flat->y,0.f);
    }
}
TEST(World, ConfigurationClipsPartialChunk) {
    vlr::WorldConfiguration config;
    config.size={17,5};
    config.flatShowcase=false;
    vlr::World world(definitions(),config);
    world.loadAround(0,0);
    EXPECT_EQ(world.voxel({16,-1,4}).id(),1u);
    EXPECT_TRUE(world.voxel({17,-1,4}).isAir());
    EXPECT_TRUE(world.voxel({16,-1,5}).isAir());
    EXPECT_FALSE(world.destination({16.5f,0,4.5f},1,0));
    EXPECT_FALSE(world.destination({16.5f,0,4.5f},0,1));
}

TEST(WorldConfiguration, LoadsTheConfiguredDimensionsAndVerticalRange) {
    const auto path=std::filesystem::path(VLR_TEST_ASSETS).parent_path()/"resources/config/world.json";
    const auto config=vlr::WorldConfiguration::load(path);
    EXPECT_EQ(config.size.x,1024u);
    EXPECT_EQ(config.size.y,1024u);
    EXPECT_EQ(config.minY,-32);
    EXPECT_EQ(config.maxY,100);
    EXPECT_EQ(config.oceanBorderChunks,10u);
    EXPECT_EQ(config.macroCellSize,4u);
    EXPECT_EQ(config.landmassCount,1u);
    EXPECT_EQ(config.seaLevel,0);
    EXPECT_EQ(config.plateauHeight,5u);
}
