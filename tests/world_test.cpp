#include "container/json/object.hpp"
#include "engine/engine_headless.hpp"
#include "movement/system.hpp"
#include "npc.hpp"
#include "player.hpp"
#include "primitive3d/mesh.hpp"
#include "world/voxel_atlas.hpp"
#include "world/world.hpp"
#include <chrono>
#include <fstream>
#include <gtest/gtest.h>
#include <stdexcept>
#include <set>

namespace
{
	spk::Voxel::Definition::Registry definitions()
	{
		spk::Voxel::Definition::Registry::Builder registry;
		const auto add = [&](unsigned id, const char *name) {
			spk::Voxel::Shape::Builder builder;
			builder.addFromJSON(spk::JSON::Value::loadFromFile(std::filesystem::path(VLR_TEST_ASSETS) / (std::string(name) + ".json")));
			const auto shape = builder.build();
			spk::Voxel::Definition::SlotMapping slots;
			for (const auto &slot : shape.slots())
			{
				slots.emplace(slot.name, spk::Voxel::Definition::Slot{"test", 1.f});
			}
			registry.add(id, spk::Voxel::Definition(shape, std::move(slots)));
		};
		add(1, "cube");
		add(2, "cube");
		add(3, "slope");
		add(4, "stair");
		add(5, "slab");
		return registry.build();
	}
	bool loadAround(vlr::World &world, int x, int z)
	{
		std::set<spk::World::ChunkCoordinate> before;
		for (const auto &[coordinate, entry] : world.chunks())
		{
			before.insert(coordinate);
		}
		spk::EngineHeadless engine;
		auto &streaming = world.attach(engine);
		spk::Entity3D observerEntity("Test observer");
		observerEntity.transform().place({static_cast<float>(x), 0.f, static_cast<float>(z)});
		auto &observer = observerEntity.addComponent<spk::World::WorldObserver>(world.interest());
		observer.activate();
		engine.addEntity(&observerEntity);
		world.waitForInterest(streaming, observer);
		world.chunks().detach();
		std::set<spk::World::ChunkCoordinate> after;
		for (const auto &[coordinate, entry] : world.chunks())
		{
			after.insert(coordinate);
		}
		return before != after;
	}
}
TEST(World, FlatTerrainAndCrossChunkNavigation)
{
	vlr::WorldConfiguration config;
	config.flatShowcase = false;
	config.size = {32, 32};
	vlr::World world(definitions(), config);
	ASSERT_TRUE(loadAround(world, 0, 0));
	EXPECT_EQ(world.voxel({15, -1, 0}).id(), 1u);
	EXPECT_EQ(world.voxel({16, -1, 0}).id(), 1u);
	auto target = world.destination({15.5f, 0, .5f}, 1, 0);
	ASSERT_TRUE(target);
	EXPECT_FLOAT_EQ(target->x, 16.5f);
	EXPECT_FLOAT_EQ(target->y, 0.f);
	EXPECT_FALSE(world.destination({.5f, 0, .5f}, -1, 0));
	EXPECT_FALSE(world.destination({.5f, 0, .5f}, 1, 1));
	EXPECT_FALSE(world.destination({31.5f, 0, .5f}, 1, 0));
}
TEST(World, NavigationReflectsActualVoxelEdits)
{
	vlr::WorldConfiguration config;
	config.flatShowcase = false;
	vlr::World world(definitions(), config);
	loadAround(world, 0, 0);
	auto &chunk = world.chunks().at({0, -1, 0});
	spk::Voxel::Volume::Builder volume({16, 16, 16});
	volume.load(chunk.volume());
	volume.erase({1, 15, 0});
	chunk.setVolume(volume.build());
	EXPECT_FALSE(world.destination({.5f, 0, .5f}, 1, 0));
}
TEST(World, ShowcaseWallRejectsAndSlabAllows)
{
	vlr::World world(definitions());
	loadAround(world, 0, 0);
	EXPECT_EQ(world.voxel({14, 2, 6}).id(), 2u);
	EXPECT_FALSE(world.destination({13.5f, 0, 6.5f}, 1, 0));
	const auto slab = world.destination({10.5f, 0, 2.5f}, 0, 1);
	ASSERT_TRUE(slab);
	EXPECT_FLOAT_EQ(slab->y, .5f);
}
TEST(Shape, SlabCachedTopAndBottom)
{
	const auto defs = definitions();
	const vlr::Shape slab(defs.at(5).shape());
	const auto &top = slab.surfaces(vlr::Shape::Horizontal::XPositive, vlr::Shape::Vertical::YPositive);
	ASSERT_TRUE(top.top.center);
	ASSERT_TRUE(top.bottom.center);
	EXPECT_FLOAT_EQ(*top.top.center, .5f);
	EXPECT_FLOAT_EQ(*top.bottom.center, 0.f);
	const auto &flipped = slab.surfaces(vlr::Shape::Horizontal::ZPositive, vlr::Shape::Vertical::YNegative);
	ASSERT_TRUE(flipped.top.center);
	EXPECT_FLOAT_EQ(*flipped.top.center, 1.f);
}

TEST(Entity, MandatoryComponentAndPlayerControllerAreConstructedAutomatically)
{
	using namespace std::chrono_literals;
	vlr::Player player("Player", 250ms);
	vlr::NPC npc("NPC", 500ms);
	EXPECT_EQ(&player.movement(), player.getComponent<vlr::Movement::Component>());
	EXPECT_EQ(&npc.movement(), npc.getComponent<vlr::Movement::Component>());
	EXPECT_EQ(&player.movementInfo(), player.getComponent<vlr::Movement::Info>());
	EXPECT_EQ(&npc.movementInfo(), npc.getComponent<vlr::Movement::Info>());
	EXPECT_EQ(&player.movement().info(), &player.movementInfo());
	EXPECT_EQ(&npc.movement().info(), &npc.movementInfo());
	EXPECT_TRUE(player.movementInfo().isActive());
	EXPECT_TRUE(npc.movementInfo().isActive());
	EXPECT_EQ(&player.controller(), player.getBehaviour<vlr::PlayerController>());
	EXPECT_EQ(player.camera().owner()->parent()->parent(), &player);
	EXPECT_EQ(&player.body(), player.getComponent<vlr::BodyComponent>());
	EXPECT_EQ(&npc.body(), npc.getComponent<vlr::BodyComponent>());
	EXPECT_EQ(player.body().entity().getComponent<vlr::BodyComponent>(), nullptr);
	EXPECT_EQ(npc.body().entity().getComponent<vlr::BodyComponent>(), nullptr);
	EXPECT_EQ(player.body().owner(), &player);
	EXPECT_EQ(npc.body().owner(), &npc);
	EXPECT_EQ(player.cameraHolder().parent(), &player);
	EXPECT_EQ(player.camera().owner()->parent(), &player.cameraHolder());
	EXPECT_EQ(&player.camera(), &player.cameraHolder().camera());
	EXPECT_EQ(player.body().entity().parent(), &player);
	EXPECT_EQ(npc.body().entity().parent(), &npc);
	EXPECT_TRUE(player.body().isActive());
	EXPECT_TRUE(npc.body().isActive());
	EXPECT_EQ(npc.getBehaviour<vlr::PlayerController>(), nullptr);
	EXPECT_TRUE(player.movement().isActive());
	EXPECT_TRUE(npc.movement().isActive());
	EXPECT_TRUE(player.controller().isActive());
	EXPECT_EQ(&player.worldObserver(), player.getComponent<spk::World::WorldObserver>());
	EXPECT_TRUE(player.worldObserver().isActive());
	EXPECT_EQ(player.movementInfo().moveSpeed(), 250ms);
	EXPECT_EQ(npc.movementInfo().moveSpeed(), 500ms);
	EXPECT_FLOAT_EQ(player.movementInfo().height(), 2.f);
	EXPECT_FLOAT_EQ(npc.movementInfo().height(), 2.f);
	const vlr::Player &view = player;
	EXPECT_EQ(&view.movement(), &player.movement());
	EXPECT_EQ(&view.movementInfo(), &player.movementInfo());
	EXPECT_EQ(&view.controller(), &player.controller());
	EXPECT_EQ(&view.body(), &player.body());
	EXPECT_EQ(&view.cameraHolder(), &player.cameraHolder());
	EXPECT_EQ(&view.camera(), &player.camera());
}

TEST(MovementComponent, RejectsInvalidSpeed)
{
	using namespace std::chrono_literals;
	EXPECT_THROW(vlr::NPC("Invalid", 0ms), std::invalid_argument);
	vlr::NPC npc("NPC", 250ms);
	EXPECT_THROW(npc.movementInfo().setMoveSpeed(-1ms), std::invalid_argument);
	EXPECT_EQ(npc.movementInfo().moveSpeed(), 250ms);
	EXPECT_FALSE(npc.movement().moving());
}

TEST(MovementComponent, IndependentSpeedsAndChangesApplyToNextStep)
{
	using namespace std::chrono_literals;
	vlr::WorldConfiguration config;
	config.flatShowcase = false;
	vlr::World world(definitions(), config);
	loadAround(world, 0, 0);
	spk::EngineHeadless engine;
	auto &system = engine.addSystem<vlr::Movement::System>(world);
	vlr::Player player("Player", 125ms);
	vlr::NPC npc("NPC", 500ms);
	engine.addEntity(&player);
	engine.addEntity(&npc);
	ASSERT_TRUE(system.place(player, {.5f, 0, .5f}));
	ASSERT_TRUE(system.place(npc, {.5f, 0, 2.5f}));
	auto update = [&](vlr::Movement::Duration delta) {
		spk::UpdateContext context{delta, delta};
		engine.updateState(context);
	};
	vlr::Services::EventCenter::EntityMovementRequested.trigger(&player, {1, 0, 0});
	vlr::Services::EventCenter::EntityMovementRequested.trigger(&npc, {1, 0, 0});
	update(100ms);
	EXPECT_FLOAT_EQ(player.movement().progress(), .8f);
	EXPECT_FLOAT_EQ(npc.movement().progress(), .2f);
	player.movementInfo().setMoveSpeed(400ms);
	update(25ms);
	EXPECT_FALSE(player.movement().moving());
	EXPECT_FLOAT_EQ(player.transform().position().x, 1.5f);
	update(100ms);
	EXPECT_FLOAT_EQ(player.movement().progress(), .25f);
	EXPECT_FLOAT_EQ(player.transform().position().x, 1.75f);
}

TEST(MovementComponent, IrregularUpdatesAndStopAtDestination)
{
	using namespace std::chrono_literals;
	vlr::WorldConfiguration config;
	config.flatShowcase = false;
	vlr::World world(definitions(), config);
	loadAround(world, 0, 0);
	spk::EngineHeadless engine;
	auto &system = engine.addSystem<vlr::Movement::System>(world);
	vlr::NPC npc("NPC", 250ms);
	engine.addEntity(&npc);
	ASSERT_TRUE(system.place(npc, {.5f, 0, .5f}));
	auto update = [&](vlr::Movement::Duration delta) {
		spk::UpdateContext context{delta, delta};
		engine.updateState(context);
	};
	vlr::Services::EventCenter::EntityMovementRequested.trigger(&npc, {1, 0, 0});
	update(17ms);
	EXPECT_FLOAT_EQ(npc.movement().progress(), .068f);
	update(-50ms);
	EXPECT_FLOAT_EQ(npc.movement().progress(), .068f);
	update(220ms);
	EXPECT_FLOAT_EQ(npc.movement().progress(), .948f);
	update(20ms);
	EXPECT_FLOAT_EQ(npc.movement().progress(), .028f);
	EXPECT_NEAR(npc.transform().position().x, 1.528f, .000001f);
	vlr::Services::EventCenter::EntityMovementRequested.trigger(&npc, {});
	update(493ms);
	EXPECT_FALSE(npc.movement().moving());
	EXPECT_EQ(npc.transform().position(), (spk::Vector3{2.5f, 0, .5f}));
	EXPECT_EQ(world.occupancy().occupant({2, -1, 0}), &npc);
}

TEST(MovementComponent, InterpolatesAllAxesOnRealTerrain)
{
	using namespace std::chrono_literals;
	vlr::World world(definitions());
	loadAround(world, 0, 0);
	spk::EngineHeadless engine;
	auto &system = engine.addSystem<vlr::Movement::System>(world);
	vlr::NPC npc("NPC", 250ms);
	engine.addEntity(&npc);
	const spk::Vector3 source{10.5f, 0, 2.5f};
	const auto destination = world.destination(source, 0, 1);
	ASSERT_TRUE(destination);
	ASSERT_TRUE(system.place(npc, source));
	vlr::Services::EventCenter::EntityMovementRequested.trigger(&npc, {0, 0, 1});
	spk::UpdateContext first{125ms, 125ms};
	engine.updateState(first);
	EXPECT_EQ(npc.transform().position(), spk::Vector3::lerp(source, *destination, .5f));
	vlr::Services::EventCenter::EntityMovementRequested.trigger(&npc, {});
	spk::UpdateContext second{250ms, 125ms};
	engine.updateState(second);
	EXPECT_EQ(npc.transform().position(), *destination);
	EXPECT_FALSE(npc.movement().moving());
}

TEST(MovementSystem, ReservesBothCellsAndRejectsCompetingEntities)
{
	using namespace std::chrono_literals;
	vlr::WorldConfiguration config;
	config.flatShowcase = false;
	vlr::World world(definitions(), config);
	loadAround(world, 0, 0);
	spk::EngineHeadless engine;
	auto &system = engine.addSystem<vlr::Movement::System>(world);
	vlr::Player player("Player", 250ms);
	vlr::NPC npc("NPC", 500ms);
	engine.addEntity(&player);
	engine.addEntity(&npc);
	auto &playerMovement = player.movement();
	ASSERT_TRUE(system.place(player, {.5f, 0, .5f}));
	ASSERT_TRUE(system.place(npc, {2.5f, 0, .5f}));
	ASSERT_FALSE(system.place(npc, {.5f, 0, .5f}));
	auto update = [&](std::chrono::steady_clock::duration delta) {
		spk::UpdateContext context{delta, delta};
		engine.updateState(context);
	};
	vlr::Services::EventCenter::EntityMovementRequested.trigger(&player, {1, 0, 0});
	update(100ms);
	EXPECT_EQ(world.occupancy().occupant({0, -1, 0}), &player);
	EXPECT_EQ(world.occupancy().occupant({1, -1, 0}), &player);
	EXPECT_NEAR(player.transform().position().x, .9f, .0001f);
	vlr::Services::EventCenter::EntityMovementRequested.trigger(&player, {});
	vlr::Services::EventCenter::EntityMovementRequested.trigger(&npc, {-1, 0, 0});
	update(150ms);
	EXPECT_FALSE(playerMovement.moving());
	EXPECT_EQ(world.occupancy().occupant({0, -1, 0}), nullptr);
	EXPECT_EQ(world.occupancy().occupant({1, -1, 0}), &player);
	EXPECT_FLOAT_EQ(npc.transform().position().x, 2.5f);
	system.remove(player);
	update(250ms);
	EXPECT_EQ(world.occupancy().occupant({1, -1, 0}), &npc);
	EXPECT_EQ(world.occupancy().occupant({2, -1, 0}), &npc);
	EXPECT_FLOAT_EQ(npc.transform().position().x, 2.f);
	update(250ms);
	EXPECT_EQ(world.occupancy().occupant({2, -1, 0}), nullptr);
	EXPECT_FLOAT_EQ(npc.transform().position().x, 1.5f);
}

TEST(MovementSystem, PublishesCoordinatesAndPreservesRemainingTime)
{
	using namespace std::chrono_literals;
	vlr::WorldConfiguration config;
	config.flatShowcase = false;
	vlr::World world(definitions(), config);
	loadAround(world, 0, 0);
	spk::EngineHeadless engine;
	auto &system = engine.addSystem<vlr::Movement::System>(world);
	vlr::NPC entity("Moving NPC", 250ms);
	engine.addEntity(&entity);
	ASSERT_TRUE(system.place(entity, {.5f, 0, .5f}));
	std::vector<vlr::Movement::Event> starts;
	std::vector<vlr::Movement::Event> finishes;
	auto started = vlr::Services::EventCenter::EntityMovementStarted.subscribe([&](vlr::Movement::Event movement) {
		EXPECT_EQ(world.occupancy().occupant(movement.source), movement.entity);
		EXPECT_EQ(world.occupancy().occupant(movement.destination), movement.entity);
		starts.push_back(movement);
	});
	auto finished = vlr::Services::EventCenter::EntityMovementFinished.subscribe([&](vlr::Movement::Event movement) {
		EXPECT_EQ(world.occupancy().occupant(movement.source), nullptr);
		EXPECT_EQ(world.occupancy().occupant(movement.destination), movement.entity);
		finishes.push_back(movement);
	});
	vlr::Services::EventCenter::EntityMovementRequested.trigger(&entity, {1, 0, 0});
	spk::UpdateContext context{600ms, 600ms};
	engine.updateState(context);
	ASSERT_EQ(starts.size(), 3u);
	ASSERT_EQ(finishes.size(), 2u);
	EXPECT_EQ(starts.front().entity, &entity);
	EXPECT_EQ(starts.front().source, (spk::Vector3Int{0, -1, 0}));
	EXPECT_EQ(starts.front().destination, (spk::Vector3Int{1, -1, 0}));
	EXPECT_FLOAT_EQ(entity.transform().position().x, 2.9f);
	EXPECT_EQ(world.occupancy().occupant({2, -1, 0}), &entity);
	EXPECT_EQ(world.occupancy().occupant({3, -1, 0}), &entity);
}
TEST(World, StreamsAroundChunkBoundaries)
{
	vlr::WorldConfiguration config;
	config.flatShowcase = false;
	vlr::World world(definitions(), config);
	ASSERT_TRUE(loadAround(world, 0, 0));
	EXPECT_FALSE(loadAround(world, 1, 1));
	ASSERT_TRUE(loadAround(world, 64, 0));
	EXPECT_FALSE(world.chunks().contains({0, -1, 0}));
	EXPECT_TRUE(world.chunks().contains({4, -1, 0}));
	EXPECT_TRUE(world.destination({64.5f, 0, .5f}, 1, 0));
}
TEST(World, AscendsSlopeAndReturnsThroughRealGeometry)
{
	vlr::World world(definitions());
	loadAround(world, 0, 0);
	spk::Vector3 position{6.5f, 0, 2.5f};
	for (int z = 3; z <= 12; ++z)
	{
		auto target = world.destination(position, 0, 1);
		ASSERT_TRUE(target) << "z=" << z;
		position = *target;
	}
	EXPECT_FLOAT_EQ(position.y, .5f);
	auto flat = world.destination(position, 0, 1);
	ASSERT_TRUE(flat);
	EXPECT_FLOAT_EQ(flat->y, 0.f);
}

TEST(World, AscendsStairsAndSlabsFromActualVoxels)
{
	vlr::World world(definitions());
	loadAround(world, 0, 0);
	for (const float x : {2.5f, 10.5f})
	{
		spk::Vector3 position{x, 0, 2.5f};
		for (int z = 3; z <= 12; ++z)
		{
			const auto target = world.destination(position, 0, 1);
			ASSERT_TRUE(target) << "x=" << x << " z=" << z;
			position = *target;
		}
		EXPECT_FLOAT_EQ(position.y, x == 2.5f ? 1.f : .5f);
		const auto flat = world.destination(position, 0, 1);
		ASSERT_TRUE(flat);
		EXPECT_FLOAT_EQ(flat->y, 0.f);
	}
}
TEST(World, ConfigurationClipsPartialChunk)
{
	vlr::WorldConfiguration config;
	config.size = {17, 5};
	config.flatShowcase = false;
	vlr::World world(definitions(), config);
	loadAround(world, 0, 0);
	EXPECT_EQ(world.voxel({16, -1, 4}).id(), 1u);
	EXPECT_TRUE(world.voxel({17, -1, 4}).isAir());
	EXPECT_TRUE(world.voxel({16, -1, 5}).isAir());
	EXPECT_FALSE(world.destination({16.5f, 0, 4.5f}, 1, 0));
	EXPECT_FALSE(world.destination({16.5f, 0, 4.5f}, 0, 1));
}

TEST(WorldConfiguration, LoadsTheConfiguredDimensionsAndVerticalRange)
{
	const auto path = std::filesystem::path(VLR_TEST_ASSETS).parent_path() / "resources/config/world.json";
	const auto config = vlr::WorldConfiguration::load(path);
	EXPECT_EQ(config.size.x, 1024u);
	EXPECT_EQ(config.size.y, 1024u);
	EXPECT_EQ(config.minY, -32);
	EXPECT_EQ(config.maxY, 100);
	EXPECT_EQ(config.oceanBorderChunks, 10u);
	EXPECT_EQ(config.macroCellSize, 4u);
	EXPECT_EQ(config.landmassCount, 1u);
	EXPECT_EQ(config.seaLevel, 0);
	EXPECT_EQ(config.plateauHeight, 5u);
}

TEST(Shape, SamplesOnlyCenterAndCardinalEdgesForAllOrientations)
{
	const auto defs = definitions();
	const vlr::Shape slab(defs.at(5).shape());
	static_assert(vlr::Cardinal4::Directions.size() == 4);
	for (auto h : {vlr::Shape::Horizontal::XPositive, vlr::Shape::Horizontal::XNegative, vlr::Shape::Horizontal::ZPositive, vlr::Shape::Horizontal::ZNegative})
	{
		for (auto v : {vlr::Shape::Vertical::YPositive, vlr::Shape::Vertical::YNegative})
		{
			const auto &surfaces = slab.surfaces(h, v);
			const float top = v == vlr::Shape::Vertical::YPositive ? .5f : 1.f;
			const float bottom = v == vlr::Shape::Vertical::YPositive ? 0.f : .5f;
			ASSERT_TRUE(surfaces.top.center);
			ASSERT_TRUE(surfaces.bottom.center);
			EXPECT_FLOAT_EQ(*surfaces.top.center, top);
			EXPECT_FLOAT_EQ(*surfaces.bottom.center, bottom);
			ASSERT_EQ(surfaces.top.edges.size(), 4u);
			ASSERT_EQ(surfaces.bottom.edges.size(), 4u);
			for (std::size_t i = 0; i < vlr::Cardinal4::Directions.size(); ++i)
			{
				ASSERT_TRUE(surfaces.top.edges[i]);
				ASSERT_TRUE(surfaces.bottom.edges[i]);
				EXPECT_FLOAT_EQ(*surfaces.top.edges[i], top);
				EXPECT_FLOAT_EQ(*surfaces.bottom.edges[i], bottom);
				const auto &d = vlr::Cardinal4::Directions[i];
				const auto &opposite = vlr::Cardinal4::Directions[vlr::Cardinal4::opposite(i)];
				EXPECT_EQ(d[0], -opposite[0]);
				EXPECT_EQ(d[1], -opposite[1]);
			}
		}
	}
}

TEST(World, ConnectsAllCardinalDirectionsAndRejectsAllDiagonals)
{
	vlr::WorldConfiguration config;
	config.flatShowcase = false;
	vlr::World world(definitions(), config);
	loadAround(world, 16, 16);
	const spk::Vector3 position{16.5f, 0.f, 16.5f};
	const auto coordinate = world.surfaceAt(position);
	ASSERT_TRUE(coordinate);
	const auto *cell = world.navigationCell(*coordinate);
	ASSERT_NE(cell, nullptr);
	EXPECT_EQ(cell->heights, (std::array<float, 5>{1.f, 1.f, 1.f, 1.f, 1.f}));
	EXPECT_FLOAT_EQ(cell->headroom, 10.f);
	for (const auto &direction : vlr::Cardinal4::Directions)
	{
		const auto route = world.route(position, direction[0], direction[1]);
		ASSERT_TRUE(route);
		EXPECT_FLOAT_EQ(route->destination.x, position.x + direction[0]);
		EXPECT_FLOAT_EQ(route->destination.z, position.z + direction[1]);
		const auto reverse = world.route(route->destination, -direction[0], -direction[1]);
		ASSERT_TRUE(reverse);
		EXPECT_FLOAT_EQ(reverse->destination.x, position.x);
		EXPECT_FLOAT_EQ(reverse->destination.z, position.z);
	}
	for (int dx : {-1, 1})
	{
		for (int dz : {-1, 1})
		{
			EXPECT_FALSE(world.route(position, dx, dz));
		}
	}
}

TEST(VoxelAtlas, PackedSectionsAndShapeLocalUVs)
{
	using Atlas = vlr::VoxelAtlas;
	EXPECT_EQ(Atlas::Columns, 10u);
	EXPECT_EQ(Atlas::Rows, 10u);
	EXPECT_LE(Atlas::Sprites.size(), Atlas::Columns);
	EXPECT_LE(Atlas::Materials.size(), Atlas::Rows);
	for (std::size_t i = 0; i < Atlas::Sprites.size(); ++i)
	{
		for (std::size_t j = i + 1; j < Atlas::Sprites.size(); ++j)
		{
			EXPECT_NE(Atlas::Sprites[i].name, Atlas::Sprites[j].name);
		}
	}
	const auto defs = definitions();
	constexpr std::array<std::string_view, 5> shapeNames{"cube", "cube", "slope", "stair", "slab"};
	for (unsigned id = 1; id <= 5; ++id)
	{
		const auto &shape = defs.at(id).shape();
		for (const auto &slot : shape.slots())
		{
			EXPECT_TRUE(std::any_of(Atlas::Sprites.begin(), Atlas::Sprites.end(), [&](const auto &sprite) {
				return sprite.name == Atlas::spriteFor(shapeNames[id - 1], slot.name);
			}));
		}
		for (const auto &triangle : shape.instance().triangles())
		{
			for (const auto &vertex : triangle.vertices)
			{
				EXPECT_GE(vertex.uv.x, 0.f);
				EXPECT_LE(vertex.uv.x, 1.f);
				EXPECT_GE(vertex.uv.y, 0.f);
				EXPECT_LE(vertex.uv.y, 1.f);
			}
		}
	}
	const auto &stair = defs.at(4).shape();
	for (const auto *slot : {"bottom", "side", "top", "profile", "profileMirrored", "riser"})
	{
		EXPECT_TRUE(std::any_of(stair.slots().begin(), stair.slots().end(), [&](const auto &s) {
			return s.name == slot;
		}));
	}
	const auto path = std::filesystem::path(VLR_TEST_ASSETS).parent_path() / "resources/texture/atlas.png";
	std::ifstream input(path, std::ios::binary);
	ASSERT_TRUE(input);
	std::array<unsigned char, 24> header{};
	ASSERT_TRUE(input.read(reinterpret_cast<char *>(header.data()), header.size()));
	const auto read = [&](unsigned offset) {
		return (unsigned(header[offset]) << 24) | (unsigned(header[offset + 1]) << 16) |
			   (unsigned(header[offset + 2]) << 8) | unsigned(header[offset + 3]);
	};
	EXPECT_NO_THROW((void)Atlas::spriteSize(read(16), read(20)));
}

TEST(VoxelAtlas, SemanticSlotsResolveToPackedSprites)
{
	using Atlas = vlr::VoxelAtlas;
	EXPECT_EQ(Atlas::spriteFor("cube", "top"), "A");
	EXPECT_EQ(Atlas::spriteFor("slab", "profile"), "B1");
	EXPECT_EQ(Atlas::spriteFor("slab", "top"), "B2");
	EXPECT_EQ(Atlas::spriteFor("slope", "profile"), "C1");
	EXPECT_EQ(Atlas::spriteFor("slope", "top"), "C2");
	EXPECT_EQ(Atlas::spriteFor("slope", "bottom"), "C3");
	EXPECT_EQ(Atlas::spriteFor("stair", "profile"), "D1");
	EXPECT_EQ(Atlas::spriteFor("stair", "profileMirrored"), "D2");
	EXPECT_EQ(Atlas::spriteFor("stair", "top"), "D3");
	EXPECT_EQ(Atlas::spriteFor("stair", "riser"), "D3");
	EXPECT_EQ(Atlas::spriteFor("stair", "top"), Atlas::spriteFor("stair", "riser"));
	EXPECT_THROW(Atlas::spriteFor("slab", "unknown"), std::invalid_argument);
}

TEST(VoxelAtlas, PartialFacesUseHalfOfSquareSprite)
{
	const auto defs = definitions();
	const auto check = [&](unsigned id, std::string_view slot, float expectedMin, float expectedMax) {
		const auto &shape = defs.at(id).shape();
		for (auto h : {vlr::Shape::Horizontal::XPositive, vlr::Shape::Horizontal::XNegative, vlr::Shape::Horizontal::ZPositive, vlr::Shape::Horizontal::ZNegative})
		{
			for (auto v : {vlr::Shape::Vertical::YPositive, vlr::Shape::Vertical::YNegative})
			{
				float minU = 1.f;
				float maxU = 0.f;
				float minV = 1.f;
				float maxV = 0.f;
				unsigned count = 0;
				for (const auto &triangle : shape.instance({h, v}).triangles())
				{
					if (triangle.slotKey != slot)
					{
						continue;
					}
					for (const auto &vertex : triangle.vertices)
					{
						++count;
						EXPECT_GE(vertex.uv.y, expectedMin);
						EXPECT_LE(vertex.uv.y, expectedMax);
						minU = std::min(minU, vertex.uv.x);
						maxU = std::max(maxU, vertex.uv.x);
						minV = std::min(minV, vertex.uv.y);
						maxV = std::max(maxV, vertex.uv.y);
					}
				}
				ASSERT_GT(count, 0u);
				EXPECT_FLOAT_EQ(minU, 0.f);
				EXPECT_FLOAT_EQ(maxU, 1.f);
				EXPECT_FLOAT_EQ(minV, expectedMin);
				EXPECT_FLOAT_EQ(maxV, expectedMax);
			}
		}
	};
	check(5, "profile", .5f, 1.f);
	check(4, "top", 0.f, .5f);
	check(4, "riser", .5f, 1.f);
}

TEST(VoxelAtlas, SpriteSizeScalesWithTextureResolution)
{
	using Atlas = vlr::VoxelAtlas;
	for (const unsigned size : {8u, 16u, 32u, 64u, 128u})
	{
		const unsigned width = Atlas::Columns * size;
		const unsigned height = Atlas::Rows * size;
		EXPECT_EQ(Atlas::spriteSize(width, height), size);
	}
	EXPECT_THROW(Atlas::spriteSize(0, 0), std::invalid_argument);
	EXPECT_THROW(Atlas::spriteSize(161, 160), std::invalid_argument);
	EXPECT_THROW(Atlas::spriteSize(160, 320), std::invalid_argument);
	EXPECT_THROW(Atlas::spriteSize(150, 150), std::invalid_argument);
	EXPECT_THROW(Atlas::spriteSize(144, 48), std::invalid_argument);
}

TEST(World, MeasuresHeadroomAndFiltersByEntityHeight)
{
	using namespace std::chrono_literals;
	vlr::WorldConfiguration config;
	config.flatShowcase = false;
	vlr::World world(definitions(), config);
	loadAround(world, 0, 0);
	auto &chunk = world.chunks().at({0, 0, 0});
	spk::Voxel::Volume::Builder volume({16, 16, 16});
	volume.load(chunk.volume());
	volume.set({1, 1, 0}, 2);
	volume.set({1, 3, 2}, 2);
	volume.set({1, 0, 4}, 2);
	volume.set({1, 10, 6}, 2);
	chunk.setVolume(volume.build());
	world.rebuildNavigation();

	const auto *low = world.navigationCell({1, -1, 0});
	ASSERT_NE(low, nullptr);
	EXPECT_FLOAT_EQ(low->headroom, 1.f);
	const auto *medium = world.navigationCell({1, -1, 2});
	ASSERT_NE(medium, nullptr);
	EXPECT_FLOAT_EQ(medium->headroom, 3.f);
	EXPECT_EQ(world.navigationCell({1, -1, 4}), nullptr);
	const auto *high = world.navigationCell({1, -1, 6});
	ASSERT_NE(high, nullptr);
	EXPECT_FLOAT_EQ(high->headroom, 10.f);
	EXPECT_TRUE(world.destination({.5f, 0.f, .5f}, 1, 0, 1.f));
	EXPECT_FALSE(world.destination({.5f, 0.f, .5f}, 1, 0, 2.f));
	EXPECT_TRUE(world.destination({.5f, 0.f, 2.5f}, 1, 0, 3.f));
	EXPECT_FALSE(world.destination({.5f, 0.f, 2.5f}, 1, 0, 4.f));

	spk::EngineHeadless engine;
	auto &system = engine.addSystem<vlr::Movement::System>(world);
	vlr::NPC small("Small", 250ms, 1.f);
	vlr::NPC tall("Tall", 250ms, 4.f);
	EXPECT_FLOAT_EQ(small.movementInfo().height(), 1.f);
	EXPECT_FLOAT_EQ(tall.movementInfo().height(), 4.f);
	EXPECT_THROW((vlr::NPC{"Invalid height", 250ms, 0.f}), std::invalid_argument);
	engine.addEntity(&small);
	engine.addEntity(&tall);
	EXPECT_FALSE(system.place(tall, {1.5f, 0.f, 2.5f}));
	ASSERT_TRUE(system.place(small, {.5f, 0.f, .5f}));
	ASSERT_TRUE(system.place(tall, {.5f, 0.f, 2.5f}));
	vlr::Services::EventCenter::EntityMovementRequested.trigger(&small, {1, 0, 0});
	vlr::Services::EventCenter::EntityMovementRequested.trigger(&tall, {1, 0, 0});
	spk::UpdateContext context{250ms, 250ms};
	engine.updateState(context);
	EXPECT_EQ(small.transform().position(), (spk::Vector3{1.5f, 0.f, .5f}));
	EXPECT_EQ(tall.transform().position(), (spk::Vector3{.5f, 0.f, 2.5f}));
}

TEST(PlayerController, CardinalCameraInputAndSmoothTurns)
{
	using namespace std::chrono_literals;
	using Orientation = vlr::PlayerController::CameraOrientation;
	vlr::Services::ActionMapper.load();
	spk::EngineHeadless engine;
	vlr::Player player("Player", 250ms);
	engine.addEntity(&player);
	auto &controller = player.controller();
	const auto &camera = *player.camera().owner();
	EXPECT_EQ(camera.context(), &engine);
	EXPECT_EQ(camera.transform().position(), (spk::Vector3{0, 7.f, 9.f}));
	player.transform().place({10.f, 2.f, 3.f});
	EXPECT_EQ(camera.transform().position(spk::ReferenceFrame::World), (spk::Vector3{10.f, 9.f, 12.f}));
	spk::Keyboard keyboard;
	spk::Mouse mouse;
	spk::DeviceContext device{keyboard, mouse};
	spk::Vector3 requested{};
	auto contract = vlr::Services::EventCenter::EntityMovementRequested.subscribe([&](spk::Entity3D *entity, spk::Vector3 direction) {
		EXPECT_EQ(entity, &player);
		requested = direction;
	});
	const auto update = [&](std::chrono::steady_clock::duration delta) {
		controller.sampleInput(device, delta);
	};
	keyboard[spk::Keyboard::Z] = spk::InputState::Down;
	update(1ms);
	EXPECT_EQ(controller.cameraOrientation(), Orientation::North);
	EXPECT_EQ(requested, (spk::Vector3{0, 0, -1}));
	keyboard[spk::Keyboard::E] = spk::InputState::Down;
	update(249ms);
	EXPECT_EQ(controller.cameraOrientation(), Orientation::North);
	EXPECT_EQ(requested, (spk::Vector3{0, 0, -1}));
	update(1ms);
	EXPECT_EQ(controller.cameraOrientation(), Orientation::West);
	EXPECT_EQ(requested, (spk::Vector3{-1, 0, 0}));
	EXPECT_NEAR(controller.cameraYaw(), std::numbers::pi_v<float> / 4.f, .000001f);
	update(250ms);
	EXPECT_EQ(controller.cameraOrientation(), Orientation::West);
	const auto worldEye = camera.transform().position(spk::ReferenceFrame::World);
	EXPECT_NEAR(worldEye.x, 19.f, .00001f);
	EXPECT_NEAR(worldEye.y, 9.f, .00001f);
	EXPECT_NEAR(worldEye.z, 3.f, .00001f);
	EXPECT_EQ(camera.transform().position(), (spk::Vector3{0, 7.f, 9.f}));
	update(500ms);
	EXPECT_EQ(controller.cameraOrientation(), Orientation::West);
	const auto turnRight = [&] {
		keyboard[spk::Keyboard::E] = spk::InputState::Up;
		update(1ms);
		keyboard[spk::Keyboard::E] = spk::InputState::Down;
		update(500ms);
	};
	turnRight();
	EXPECT_EQ(controller.cameraOrientation(), Orientation::South);
	EXPECT_EQ(requested, (spk::Vector3{0, 0, 1}));
	turnRight();
	EXPECT_EQ(controller.cameraOrientation(), Orientation::East);
	EXPECT_EQ(requested, (spk::Vector3{1, 0, 0}));
	turnRight();
	EXPECT_EQ(controller.cameraOrientation(), Orientation::North);
	EXPECT_EQ(requested, (spk::Vector3{0, 0, -1}));
	keyboard[spk::Keyboard::E] = spk::InputState::Up;
	keyboard[spk::Keyboard::A] = spk::InputState::Down;
	update(500ms);
	EXPECT_EQ(controller.cameraOrientation(), Orientation::East);
	EXPECT_EQ(requested, (spk::Vector3{1, 0, 0}));
	keyboard[spk::Keyboard::A] = spk::InputState::Up;
	keyboard[spk::Keyboard::D] = spk::InputState::Down;
	update(1ms);
	EXPECT_EQ(requested, (spk::Vector3{0, 0, 1}));
	keyboard[spk::Keyboard::F] = spk::InputState::Down;
	update(1ms);
	EXPECT_TRUE(controller.firstPerson());
	EXPECT_EQ(camera.transform().position(), (spk::Vector3{0, .65f, 0}));
	update(500ms);
	EXPECT_TRUE(controller.firstPerson());
	keyboard[spk::Keyboard::F] = spk::InputState::Up;
	update(1ms);
	keyboard[spk::Keyboard::F] = spk::InputState::Down;
	update(1ms);
	EXPECT_FALSE(controller.firstPerson());
}

TEST(Player, BodyRotationIsIndependentOfCamera)
{
	using namespace std::chrono_literals;
	spk::EngineHeadless engine;
	vlr::Player player("Player", 250ms);
	engine.addEntity(&player);

	auto &body = player.body().entity();
	const auto &camera = *player.camera().owner();
	ASSERT_EQ(body.parent(), &player);
	ASSERT_EQ(camera.parent()->parent(), &player);
	ASSERT_NE(camera.parent(), &body);
	EXPECT_EQ(body.context(), &engine);
	EXPECT_EQ(body.transform().position(), spk::Vector3{});

	player.transform().place({4.f, 2.f, 8.f});
	const auto cameraPosition = camera.transform().position(spk::ReferenceFrame::World);
	const auto cameraRotation = camera.transform().rotation(spk::ReferenceFrame::World);
	const auto playerRotation = player.transform().rotation();
	const auto bodyRotation = body.transform().rotation();

	body.transform().setEulerRotation({0.f, 90.f, 0.f});
	EXPECT_NE(body.transform().rotation(), bodyRotation);
	EXPECT_EQ(player.transform().rotation(), playerRotation);
	EXPECT_EQ(camera.transform().position(spk::ReferenceFrame::World), cameraPosition);
	EXPECT_EQ(camera.transform().rotation(spk::ReferenceFrame::World), cameraRotation);
	EXPECT_EQ(player.controller().cameraOrientation(), vlr::PlayerController::CameraOrientation::North);

	player.transform().move({1.f, 0.f, 2.f});
	EXPECT_EQ(body.transform().position(spk::ReferenceFrame::World), (spk::Vector3{5.f, 2.f, 10.f}));
	EXPECT_EQ(camera.transform().position(spk::ReferenceFrame::World), (cameraPosition + spk::Vector3{1.f, 0.f, 2.f}));
}

TEST(BodyComponent, ControlsVisualMeshOnChildEntity)
{
	using namespace std::chrono_literals;
	spk::EngineHeadless engine;
	vlr::Player player("Player", 250ms);
	engine.addEntity(&player);
	auto &body = player.body();
	auto &entity = body.entity();
	const auto *renderer = entity.getComponent<spk::ColorMesh3DRenderer>();
	ASSERT_NE(renderer, nullptr);
	EXPECT_EQ(player.getComponent<spk::ColorMesh3DRenderer>(), nullptr);
	EXPECT_EQ(renderer->owner(), &entity);
	EXPECT_TRUE(entity.isActive());
	EXPECT_TRUE(entity.isEffectivelyActive());

	const auto mesh = spk::Primitive3D::capsuleMesh({0, 1, 0}, .35f, .65f);
	body.bind(mesh);
	body.setColor({.1f, .2f, .3f});
	EXPECT_EQ(renderer->mesh().indexCount(), mesh.indexCount());
	EXPECT_FLOAT_EQ(renderer->color().r, .1f);
	EXPECT_FLOAT_EQ(renderer->color().g, .2f);
	EXPECT_FLOAT_EQ(renderer->color().b, .3f);

	entity.deactivate();
	EXPECT_FALSE(entity.isActive());
	EXPECT_FALSE(entity.isEffectivelyActive());
	EXPECT_TRUE(player.isEffectivelyActive());
	EXPECT_TRUE(player.movement().isActive());
	EXPECT_TRUE(player.camera().owner()->isEffectivelyActive());

	entity.activate();
	EXPECT_TRUE(entity.isActive());
	EXPECT_TRUE(entity.isEffectivelyActive());
}

TEST(BodyComponent, AutomaticallyParentsChildOnAttachment)
{
	spk::Entity3D owner("Owner");
	spk::Entity3D other("Other");
	vlr::BodyComponent body;
	EXPECT_EQ(body.owner(), nullptr);
	EXPECT_EQ(body.entity().parent(), nullptr);
	body.attach(&owner);
	EXPECT_EQ(body.owner(), &owner);
	EXPECT_EQ(body.entity().parent(), &owner);
	body.attach(&other);
	EXPECT_EQ(body.entity().parent(), &other);
	body.attach(nullptr);
	EXPECT_EQ(body.owner(), nullptr);
	EXPECT_EQ(body.entity().parent(), nullptr);
}

TEST(BodyComponent, RemovesOwnedChildWithComponent)
{
	spk::Entity3D owner("Owner");
	const auto initialChildren = owner.children().size();
	auto &body = owner.addComponent<vlr::BodyComponent>();
	EXPECT_EQ(body.entity().parent(), &owner);
	EXPECT_EQ(owner.children().size(), initialChildren + 1);
	owner.removeComponent(body);
	EXPECT_EQ(owner.children().size(), initialChildren);
	EXPECT_EQ(owner.getComponent<vlr::BodyComponent>(), nullptr);
}

TEST(MovementSystem, MovesComposedSparkleEntityAndReleasesRemovedComponent)
{
	using namespace std::chrono_literals;
	vlr::WorldConfiguration config;
	config.flatShowcase = false;
	vlr::World world(definitions(), config);
	loadAround(world, 0, 0);
	spk::EngineHeadless engine;
	auto &system = engine.addSystem<vlr::Movement::System>(world);
	spk::Entity3D actor("Composed actor");
	engine.addEntity(&actor);
	ASSERT_FALSE(system.place(actor, {.5f, 0, .5f}));
	auto &info = actor.addComponent<vlr::Movement::Info>(250ms);
	auto &movement = actor.addComponent<vlr::Movement::Component>(info);
	info.activate();
	movement.activate();
	ASSERT_TRUE(system.place(actor, {.5f, 0, .5f}));
	vlr::Services::EventCenter::EntityMovementRequested.trigger(&actor, {1, 0, 0});
	spk::UpdateContext context{125ms, 125ms};
	engine.updateState(context);
	EXPECT_FLOAT_EQ(actor.transform().position().x, 1.f);
	EXPECT_EQ(world.occupancy().occupant({0, -1, 0}), &actor);
	EXPECT_EQ(world.occupancy().occupant({1, -1, 0}), &actor);
	actor.removeComponent(movement);
	EXPECT_TRUE(world.occupancy().available({0, -1, 0}));
	EXPECT_TRUE(world.occupancy().available({1, -1, 0}));
	EXPECT_FALSE(system.place(actor, {.5f, 0, .5f}));
}
