#include "world_scene.hpp"
#include "collision/chunk_collider.hpp"
#include "collision/mesh_collider.hpp"
#include "container/json/object.hpp"
#include "core/context/update_context.hpp"
#include "engine/physics_component3d.hpp"
#include "geometry/geometric_mesh.hpp"
#include "graphics/material.hpp"
#include "input/device_context.hpp"
#include "light/directional.hpp"
#include "npc.hpp"
#include "primitive3d/mesh.hpp"
#include "rendering/engine/skybox.hpp"
#include "voxel/mesher.hpp"
#include "voxel/palette.hpp"
#include "voxel/renderer.hpp"
#include "voxel/rendering_system.hpp"
#include "world/voxel_atlas.hpp"
#include <algorithm>
#include <chrono>
#include <cmath>
#include <stdexcept>
#include <string>
#include <utility>

namespace vlr
{
	using namespace spk;
	constexpr Vector3 Spawn{0.5f, 0, 6.5f};

	void WorldScene::_add(std::unique_ptr<Entity> object, const Vector3 &position, const Mesh3D &mesh, const RGB &color)
	{
		object->transform().place(position);
		auto &collider = object->addComponent<MeshCollider>();
		collider.bind(Geometry::Mesh::optimizedFrom(mesh, [](const Mesh3DVertex &vertex) {
			return vertex.position;
		}));
		collider.setGroupMask(PhysicsComponent3D::PhysicsMask);
		object->body().bind(mesh);
		object->body().setColor(color);
		auto &actor = *object;
		_objects.push_back(std::move(object));
		_engine.addEntity(&actor);
	}

	void WorldScene::_loadTerrain(const std::filesystem::path &worldConfig)
	{
		_atlas = spk::SpriteSheet::open("resources/texture/atlas.png", {VoxelAtlas::Columns, VoxelAtlas::Rows});
		(void)VoxelAtlas::spriteSize(_atlas.size().x, _atlas.size().y);
		spk::Voxel::Palette::Builder palette;
		for (unsigned row = 0; row < VoxelAtlas::Materials.size(); ++row)
		{
			for (unsigned column = 0; column < VoxelAtlas::Sprites.size(); ++column)
			{
				const auto &sprite = VoxelAtlas::Sprites[column];
				const auto name = std::string(VoxelAtlas::Materials[row]) + "." + std::string(sprite.name);
				Material::Builder material;
				auto section = _atlas.sprite(spk::Vector2UInt{column, row});
				const spk::Vector2 texel{1.f / static_cast<float>(_atlas.size().x), 1.f / static_cast<float>(_atlas.size().y)};
				section.anchor += spk::Vector2{texel.x * 0.5f, texel.y * 0.5f};
				section.size -= texel;
				material.add("albedo", _atlas, section);
				palette.setMaterial(name, material.build());
			}
		}
		_palette = palette.build();
		spk::Voxel::Definition::Registry::Builder registry;
		const auto addDefinition = [&](unsigned id, const std::string &name, const std::string &material) {
			spk::Voxel::Shape::Builder shapes;
			shapes.addFromJSON(JSON::Value::loadFromFile("assets/" + name + ".json"));
			const auto shape = shapes.build();
			spk::Voxel::Definition::SlotMapping mapping;
			for (const auto &slot : shape.slots())
			{
				mapping.emplace(slot.name, spk::Voxel::Definition::Slot{material + "." + std::string(VoxelAtlas::spriteFor(name, slot.name)), 1.0f});
			}
			registry.add(id, spk::Voxel::Definition(shape, std::move(mapping)));
		};
		addDefinition(1, "cube", "grass");
		addDefinition(2, "cube", "stone");
		addDefinition(3, "slope", "stone");
		addDefinition(4, "stair", "wood");
		addDefinition(5, "slab", "wood");
		const auto definitions = registry.build();
		_world = std::make_unique<vlr::World>(definitions, WorldConfiguration::load(worldConfig));
		_chunkEdition = _world->chunks().subscribeToChunkEdition([this](const spk::World::ChunkCoordinate &coordinate) {
			_bindChunk(coordinate);
		});
		_streaming = &_world->attach(_engine);
	}

	void WorldScene::_bindChunk(const spk::World::ChunkCoordinate &coordinate)
	{
		for (auto &[key, entry] : _world->chunks())
		{
			if (key != coordinate)
			{
				continue;
			}
			const auto geometry = spk::Voxel::Mesher().bake(entry.chunk().volume(), _world->definitions());
			auto *renderer = entry.entity().getComponent<spk::Voxel::Renderer>();
			if (renderer == nullptr)
			{
				renderer = &entry.entity().addComponent<spk::Voxel::Renderer>();
				renderer->bind(_palette);
			}
			renderer->bind(geometry);
			auto *collider = entry.entity().getComponent<ChunkCollider>();
			if (collider == nullptr)
			{
				collider = &entry.entity().addComponent<ChunkCollider>();
				collider->setGroupMask(PhysicsComponent3D::PhysicsMask);
			}
			collider->bind(geometry.depthMesh());
			return;
		}
	}

	WorldScene::WorldScene(const std::filesystem::path &worldConfig)
	{
		_engine.addSystem<spk::Voxel::RenderingSystem>();
		const Vector3 sun{-5, 10, 8};
		_light.transform().place(sun);
		_light.transform().setRotation(Quaternion::lookAt(sun, {}));
		auto &light = _light.addComponent<Light::Directional>();
		light.setColor({1, 1, 1});
		light.setIntensity(0.85f);
		_engine.addEntity(&_light);

		_skyTexture = spk::Image::open("resources/texture/skybox.png");
		spk::Material::Builder skyMaterialBuilder;
		skyMaterialBuilder.add("albedo", _skyTexture);
		const auto skyMaterial = skyMaterialBuilder.build();
		auto &sky = _skyEntity.addComponent<spk::Skybox>();
		for (std::size_t face = 0; face < spk::Skybox::FaceCount; ++face)
		{
			sky.setMaterial(static_cast<spk::Skybox::Face>(face), skyMaterial);
		}
		_engine.addEntity(&_skyEntity);
		_loadTerrain(worldConfig);
		_movementSystem = &_engine.addSystem<vlr::Movement::System>(*_world);
		const Vector3 spawn{Spawn.x, 0.f, std::min(Spawn.z, static_cast<float>(_world->configuration().size.y) - .5f)};
		auto player = std::make_unique<vlr::Player>("player", std::chrono::milliseconds(250));
		_player = player.get();
		_player->worldObserver().setInterest(_world->interest());
		_add(std::move(player), spawn, Primitive3D::capsuleMesh({0, 1, 0}, 0.35f, 0.65f), {0.05f, 0.4f, 1});
		_player->body().entity().deactivate();
		auto &cameraComponent = _player->camera();
		cameraComponent.setPerspective(0.95f, static_cast<float>(Resolution.x) / Resolution.y, 0.1f, 80);
		auto &view = _engine.addView("main", &cameraComponent, Resolution);
		view.setBackgroundColor({0.06f, 0.09f, 0.14f});
		view.ambientLight().setColor({1, 1, 1});
		view.ambientLight().setIntensity(0.45f);
	}

	void WorldScene::_initializeActors()
	{
		if (_actorsReady)
		{
			return;
		}
		if (!_movementSystem->place(*_player, _player->transform().position()))
		{
			throw std::runtime_error("Invalid player spawn");
		}
		const Vector3 npcPosition{4.5f, 0.f, 6.5f};
		if (const auto cell = _world->surfaceAt(npcPosition, 2.f); cell && _world->occupancy().available(*cell))
		{
			auto npc = std::make_unique<vlr::NPC>("NPC", std::chrono::milliseconds(400));
			auto &actor = *npc;
			_add(std::move(npc), npcPosition, Primitive3D::capsuleMesh({0, 1, 0}, .35f, .65f), {.85f, .55f, .15f});
			if (!_movementSystem->place(actor, npcPosition))
			{
				throw std::runtime_error("Invalid NPC spawn");
			}
		}
		_player->body().entity().activate();
		_actorsReady = true;
	}

	void WorldScene::updateState(UpdateContext &context, const DeviceContext &device)
	{
		if (!_actorsReady)
		{
			_engine.updateState(context);
			if (_world->isInterestLoaded(_player->worldObserver()))
			{
				_initializeActors();
			}
			return;
		}
#ifdef VLR_ENABLE_MACROS
		if (_teleportObserver)
		{
			_player->controller().requestMovement({});
			_engine.updateState(context);
			return;
		}
#endif
		{
			auto &controller = _player->controller();
			const bool wasFirstPerson = controller.firstPerson();
			controller.sampleInput(device, context.deltaTime);
			if (controller.firstPerson() != wasFirstPerson)
			{
				if (controller.firstPerson())
				{
					_player->body().entity().deactivate();
				}
				else
				{
					_player->body().entity().activate();
				}
			}
		}
		const bool wasMoving = _player->movement().moving();
		_engine.updateState(context);
		_player->body().setColor((wasMoving || _player->movement().moving()) ? RGB{0.12f, 0.84f, 0.24f} : RGB{0.05f, 0.4f, 1});
	}

	spk::Engine &WorldScene::engine() noexcept
	{
		return _engine;
	}
	Player &WorldScene::player() noexcept
	{
		return *_player;
	}
	const Player &WorldScene::player() const noexcept
	{
		return *_player;
	}
	const World &WorldScene::world() const noexcept
	{
		return *_world;
	}
#ifdef VLR_ENABLE_MACROS
	bool WorldScene::ready() const noexcept
	{
		return _actorsReady;
	}

	void WorldScene::requestTeleport(const Vector3 &position)
	{
		if (!_actorsReady || _teleportObserver)
		{
			throw std::runtime_error("World is not ready for teleportation");
		}
		auto destination = std::make_unique<spk::Entity3D>("Teleport destination");
		destination->transform().place(position);
		auto &observer = destination->addComponent<spk::World::WorldObserver>(_world->interest());
		observer.activate();
		_engine.addEntity(destination.get());
		_teleportObserver = std::move(destination);
	}

	bool WorldScene::completeTeleport()
	{
		if (!_teleportObserver)
		{
			return true;
		}
		if (!_world->isInterestLoaded(*_teleportObserver->getComponent<spk::World::WorldObserver>()))
		{
			return false;
		}
		const auto position = _teleportObserver->transform().position();
		if (!_movementSystem->place(*_player, position))
		{
			throw std::runtime_error("Teleport target is not a free navigation surface");
		}
		_player->cameraHolder().restoreCaptureCamera();
		cancelTeleport();
		return true;
	}

	void WorldScene::cancelTeleport()
	{
		_teleportObserver.reset();
	}

	void WorldScene::waitForInitialWorld()
	{
		_world->waitForInterest(*_streaming, _player->worldObserver());
		_initializeActors();
	}

	void WorldScene::placePlayer(const Vector3 &position)
	{
		waitForInitialWorld();
		spk::Entity3D destination("Teleport destination");
		destination.transform().place(position);
		auto &observer = destination.addComponent<spk::World::WorldObserver>(_world->interest());
		observer.activate();
		_engine.addEntity(&destination);
		_world->waitForInterest(*_streaming, observer);
		if (!_movementSystem->place(*_player, position))
		{
			throw std::runtime_error("Teleport target is not a free navigation surface");
		}
		_player->cameraHolder().restoreCaptureCamera();
	}
#endif
}
