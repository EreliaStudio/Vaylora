#pragma once
#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdlib>
#include <iostream>
#include <memory>
#include <numbers>
#include <string>
#include <utility>
#include <vector>

#include "collision/chunk_collider.hpp"
#include "collision/mesh_collider.hpp"
#include "configuration.hpp"
#include "container/json/object.hpp"
#include "core/application.hpp"
#include "core/context/update_context.hpp"
#include "engine/physics_component3d.hpp"
#include "engine/transform3d.hpp"
#include "geometry/geometric_mesh.hpp"
#include "graphics/image.hpp"
#include "graphics/sprite_sheet.hpp"
#include "input/device_context.hpp"
#include "light/directional.hpp"
#include "movement/system.hpp"
#include "npc.hpp"
#include "player.hpp"
#include "primitive3d/mesh.hpp"
#include "rendering/engine/camera_component3d.hpp"
#include "rendering/engine/color_mesh_3d_renderer.hpp"
#include "rendering/engine/engine.hpp"
#include "rendering/engine/skybox.hpp"
#include "services/translator.hpp"
#include "shortcut_center.hpp"
#include "system/argument_parser.hpp"
#include "ui/widget/engine_widget.hpp"
#include "voxel/mesher.hpp"
#include "voxel/palette.hpp"
#include "voxel/renderer.hpp"
#include "voxel/rendering_system.hpp"
#include "world/voxel/chunk_mesher.hpp"
#include "world/voxel_atlas.hpp"
#include "world/world.hpp"
#include "world_debug_screen.hpp"
#include <filesystem>
#include <stdexcept>

namespace vlr
{
	using namespace spk;
	constexpr Vector3 Spawn{0.5f, 0, 6.5f};
	constexpr Vector2UInt Resolution{960, 540};

	// Vaylora owns grid traversal; Sparkle supplies meshes, collisions and rendering.
	class WorldWidget final : public Widget
	{
	private:
		spk::SpriteSheet _atlas;
		Palette _palette;
		Engine _engine;
		std::unique_ptr<vlr::World> _world;
		Entity3D _camera{"camera"};
		Entity3D _light{"light"};
		spk::Image _skyTexture;
		Entity3D _skyEntity{"sky"};
		std::vector<std::unique_ptr<vlr::Entity>> _objects;
		vlr::Player *_player = nullptr;
		vlr::Movement::System *_movementSystem = nullptr;
		ColorMesh3DRenderer *_playerRenderer = nullptr;
		EngineWidget _viewport;
		vlr::ShortcutCenter _shortcuts{this};
		std::unique_ptr<vlr::WorldDebugScreen> _debug;

		template <typename TEntity>
		TEntity &add(const std::string &name, const Vector3 &position, const Mesh3D &mesh, const RGB &color, Movement::Duration moveSpeed)
		{
			auto object = std::make_unique<TEntity>(name, moveSpeed);
			object->transform().place(position);
			auto &collider = object->addComponent<MeshCollider>();
			collider.bind(Geometry::Mesh::optimizedFrom(mesh, [](const Mesh3DVertex &vertex) {
				return vertex.position;
			}));
			collider.setGroupMask(PhysicsComponent3D::PhysicsMask);
			auto &renderer = object->addComponent<ColorMesh3DRenderer>();
			renderer.bind(mesh);
			renderer.setColor(color);
			auto &result = *object;
			_engine.addEntity(object.get());
			_objects.push_back(std::move(object));
			return result;
		}

		void terrain(const std::filesystem::path &worldConfig)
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
					// SpriteSheet supplies the normalized cell. Inset its edges to
					// texel centers to avoid sampling adjacent sprites with nearest filtering.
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
			_world->chunks().attach(_engine);
			_world->loadAround(0, 0);
			bindChunks();
		}

		void bindChunks()
		{
			for (auto &[coordinate, entry] : _world->chunks())
			{
				if (entry.entity().getComponent<spk::Voxel::Renderer>())
				{
					continue;
				}
				const auto geometry = spk::Voxel::Mesher().bake(entry.chunk().volume(), _world->definitions());
				auto &renderer = entry.entity().addComponent<spk::Voxel::Renderer>();
				renderer.bind(geometry);
				renderer.bind(_palette);
				auto &collider = entry.entity().addComponent<ChunkCollider>();
				collider.bind(geometry.depthMesh());
				collider.setGroupMask(PhysicsComponent3D::PhysicsMask);
			}
		}

		void camera()
		{
			if (_player)
			{
				_player->controller().applyCamera(_camera);
			}
		}

		void updateWorld(UpdateContext &context, const DeviceContext &device)
		{
			if (_player)
			{
				auto &controller = _player->controller();
				const bool wasFirstPerson = controller.firstPerson();
				controller.sampleInput(device, context.deltaTime);
				if (controller.firstPerson() != wasFirstPerson)
				{
					if (controller.firstPerson())
					{
						_playerRenderer->deactivate();
					}
					else
					{
						_playerRenderer->activate();
					}
				}
			}
			const bool wasMoving = _player && _player->movement().moving();
			_engine.updateState(context);
			if (!_player)
			{
				return;
			}
			const auto position = _player->transform().position();
			if (_world && _world->loadAround(static_cast<int>(std::floor(position.x)), static_cast<int>(std::floor(position.z))))
			{
				bindChunks();
			}
			_playerRenderer->setColor((wasMoving || _player->movement().moving()) ? RGB{0.12f, 0.84f, 0.24f} : RGB{0.05f, 0.4f, 1});
		}

	protected:
		void _onGeometryChange() override
		{
			_viewport.setGeometry(geometry().atOrigin());
			if (_debug)
			{
				_debug->setGeometry(geometry().atOrigin());
			}
		}

		void _updateState(UpdateContext &context, DeviceContext &device) override
		{
			updateWorld(context, device);
			camera();
		}

	public:
#ifdef VLR_ENABLE_MACROS
		void placePlayer(const Vector3 &position)
		{
			if (_world->loadAround(static_cast<int>(std::floor(position.x)), static_cast<int>(std::floor(position.z))))
			{
				bindChunks();
			}
			if (!_movementSystem->place(*_player, position))
			{
				throw std::runtime_error("Teleport target is not a free navigation surface");
			}
			camera();
		}

		float cameraYawDegrees() const
		{
			return _player->controller().cameraYaw() * 180.f / std::numbers::pi_v<float>;
		}
		Vector3 playerPosition() const
		{
			return _player->transform().position();
		}
		void setCaptureCamera(const Vector3 &eye, const Vector3 &target)
		{
			_camera.transform().place(eye);
			_camera.transform().setRotation(Quaternion::lookAt(eye, target));
		}
		void refreshScene()
		{
			_engine.refreshRenderSnapshot();
		}
#endif

		explicit WorldWidget(Widget *parent, const std::filesystem::path &worldConfig = "resources/config/world.json") :
			Widget("Traversal showcase", parent),
			_viewport("World", this, EngineWidget::Type::Render | EngineWidget::Type::Draw)
		{
			_engine.addSystem<spk::Voxel::RenderingSystem>();
			auto &cameraComponent = _camera.addComponent<CameraComponent3D>();
			cameraComponent.setPerspective(0.95f, static_cast<float>(Resolution.x) / Resolution.y, 0.1f, 80);
			_engine.addEntity(&_camera);
			auto &view = _engine.addView("main", &cameraComponent, Resolution);
			view.setBackgroundColor({0.06f, 0.09f, 0.14f});
			view.ambientLight().setColor({1, 1, 1});
			view.ambientLight().setIntensity(0.45f);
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
			terrain(worldConfig);
			_movementSystem = &_engine.addSystem<vlr::Movement::System>(*_world);
			const Vector3 spawn{Spawn.x, 0.f, std::min(Spawn.z, static_cast<float>(_world->configuration().size.y) - .5f)};
			_player = &add<vlr::Player>("player", spawn, Primitive3D::capsuleMesh({0, 1, 0}, 0.35f, 0.65f), {0.05f, 0.4f, 1}, std::chrono::milliseconds(250));
			_playerRenderer = _player->getComponent<ColorMesh3DRenderer>();
			if (!_movementSystem->place(*_player, spawn))
			{
				throw std::runtime_error("Invalid player spawn");
			}
			const Vector3 npcPosition{4.5f, 0.f, 6.5f};
			if (const auto cell = _world->surfaceAt(npcPosition, 2.f); cell && _world->occupancy().available(*cell))
			{
				auto &npc = add<vlr::NPC>("NPC", npcPosition, Primitive3D::capsuleMesh({0, 1, 0}, .35f, .65f), {.85f, .55f, .15f}, std::chrono::milliseconds(400));
				if (!_movementSystem->place(npc, npcPosition))
				{
					throw std::runtime_error("Invalid NPC spawn");
				}
			}
			camera();
			setGeometry(parent ? parent->geometry() : Rect2D{.anchor = {0, 0}, .size = Resolution});
			_viewport.setGeometry(geometry().atOrigin());
			_viewport.setEngine(&_engine);
			_viewport.activate();
			_debug = std::make_unique<vlr::WorldDebugScreen>(this, *_player, *_world);
			_debug->setGeometry(geometry().atOrigin());
			_shortcuts.bind("ToggleDebugScreen", [] {
				vlr::Services::EventCenter::ToggleDebugMode.trigger();
			});
			activate();
		}
	};
}
