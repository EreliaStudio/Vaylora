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

#include "collision/mesh_collider.hpp"
#include "collision/chunk_collider.hpp"
#include "world/world.hpp"
#include "world/voxel/chunk_mesher.hpp"
#include "core/application.hpp"
#include "core/context/update_context.hpp"
#include "engine/physics_component3d.hpp"
#include "engine/transform3d.hpp"
#include "geometry/primitive_mesh.hpp"
#include "input/device_context.hpp"
#include "light/directional.hpp"
#include "mesh_preview.hpp"
#include "daylight_sky.hpp"
#include "player_controller.hpp"
#include "player_locomotion.hpp"
#include "services/translator.hpp"
#include "configuration.hpp"
#include <filesystem>
#include "system/argument_parser.hpp"
#include "shortcut_center.hpp"
#include "world_debug_screen.hpp"
#include "voxel/renderer.hpp"
#include "voxel/rendering_system.hpp"
#include "voxel/mesher.hpp"
#include "voxel/palette.hpp"
#include "container/json/object.hpp"
#include "graphics/image.hpp"
#include "rendering/engine/camera_component3d.hpp"
#include "rendering/engine/color_mesh_3d_renderer.hpp"
#include "rendering/engine/engine.hpp"
#include "ui/widget/engine_widget.hpp"

namespace vlr
{
	using namespace spk;
	using Clock = std::chrono::steady_clock;
	constexpr auto FixedTick = std::chrono::milliseconds(16);
	constexpr auto MaximumFrame = std::chrono::milliseconds(250);
	constexpr Vector3 Spawn{0.5f, 0, 6.5f};
	constexpr Vector2UInt Resolution{960, 540};

	// Vaylora owns grid traversal; Sparkle supplies meshes, collisions and rendering.
	class WorldWidget final : public Widget
	{
	private:
		Texture _atlas;
		Palette _palette;
		Engine _engine;
        std::unique_ptr<vlr::World> _world;
		Entity3D _camera{"camera"};
		Entity3D _light{"light"};
        std::unique_ptr<DaylightSky> _skyTexture;
        Entity3D _skyEntity{"sky"};
		std::vector<std::unique_ptr<Entity3D>> _objects;
		Entity3D *_player = nullptr;
		vlr::PlayerController *_controller = nullptr;
        vlr::PlayerLocomotion *_locomotion = nullptr;
		ColorMesh3DRenderer *_playerRenderer = nullptr;
		EngineWidget _viewport;
		vlr::ShortcutCenter _shortcuts{this};
		std::unique_ptr<vlr::WorldDebugScreen> _debug;
		Clock::duration _accumulator{};
		Clock::duration _simulationTime{};
		bool _previousF = false;
		bool _firstPerson = false;
        float _cameraYaw=0.f, _cameraFrom=0.f, _cameraTo=0.f, _cameraProgress=1.f;
        bool _previousA=false, _previousE=false;

		Entity3D &add(const std::string &name, const Vector3 &position, const Geometry::Mesh &mesh, const RGB &color)
		{
			auto object = std::make_unique<Entity3D>(name);
			object->transform().place(position);
			auto &collider = object->addComponent<MeshCollider>();
			collider.bind(mesh);
			collider.setGroupMask(PhysicsComponent3D::PhysicsMask);
			auto &renderer = object->addComponent<ColorMesh3DRenderer>();
			renderer.bind(vlr::previewMesh(mesh));
			renderer.setColor(color);
			_engine.addEntity(object.get());
			_objects.push_back(std::move(object));
			return *_objects.back();
		}

        void terrain(const std::filesystem::path& worldConfig)
        {
            _atlas = Image::open("resources/texture/atlas.png");
            spk::Voxel::Palette::Builder palette;
            const auto addMaterial = [&](const std::string &name, unsigned x) {
                Material::Builder material;
                material.add("albedo", _atlas, Texture::Section::fromPixels(_atlas.size(), {x,0}, {16,16}));
                palette.setMaterial(name, material.build());
            };
            addMaterial("grass",0);
            addMaterial("stone",32);
            addMaterial("wood",64);
            _palette = palette.build();
            spk::Voxel::Definition::Registry::Builder registry;
            const auto addDefinition = [&](unsigned id, const std::string &name, const std::string &material) {
                spk::Voxel::Shape::Builder shapes;
                shapes.addFromJSON(JSON::Value::loadFromFile("assets/" + name + ".json"));
                const auto shape = shapes.build();
                spk::Voxel::Definition::SlotMapping mapping;
                for (const auto &slot : shape.slots())
                    mapping.emplace(slot.name, spk::Voxel::Definition::Slot{material, 1.0f});
                registry.add(id, spk::Voxel::Definition(shape, std::move(mapping)));
            };
            addDefinition(1,"cube","grass");
            addDefinition(2,"cube","stone");
            addDefinition(3,"slope","stone");
            addDefinition(4,"stair","wood");
            addDefinition(5,"slab","wood");
            const auto definitions = registry.build();
            _world=std::make_unique<vlr::World>(definitions,WorldConfiguration::load(worldConfig));
            _world->chunks().attach(_engine);
            _world->loadAround(0,0);
            bindChunks();
        }

        void bindChunks() {
            for (auto &[coordinate, entry] : _world->chunks())
            {
                if(entry.entity().getComponent<spk::Voxel::Renderer>()) continue;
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
			if(!_player) return;
            const auto position = _player->transform().position();
			const auto eye = position + (_firstPerson ? Vector3{0, 0.65f, 0} : Vector3{9.f*std::sin(_cameraYaw), 7.0f, 9.f*std::cos(_cameraYaw)});
			const auto target = position + (_firstPerson ? Vector3{std::sin(_cameraYaw), 0.65f, -std::cos(_cameraYaw)} : Vector3{0, 0.4f, 0});
			_camera.transform().place(eye);
			_camera.transform().setRotation(Quaternion::lookAt(eye, target));
		}

		void tick(Profiler &profiler)
		{
			_simulationTime += FixedTick;
			UpdateContext fixed{_simulationTime, FixedTick, profiler};
			_engine.updateState(fixed);
            if(!_player) return;
            const auto position=_player->transform().position();
            if(_world && _world->loadAround(static_cast<int>(std::floor(position.x)),static_cast<int>(std::floor(position.z)))) bindChunks();
            _playerRenderer->setColor(_locomotion->moving() ? RGB{0.12f, 0.84f, 0.24f} : RGB{0.05f, 0.4f, 1});
		}

        void requestCameraTurn(int direction) {
            if(_cameraProgress<1.f) return;
            _cameraFrom=_cameraYaw;
            _cameraTo=_cameraYaw+direction*std::numbers::pi_v<float>/2.f;
            _cameraProgress=0.f;
        }
        void advanceCamera(float seconds) {
            if(_cameraProgress>=1.f) return;
            _cameraProgress=std::min(1.f,_cameraProgress+seconds/.5f);
            const float t=_cameraProgress*_cameraProgress*(3.f-2.f*_cameraProgress);
            _cameraYaw=std::lerp(_cameraFrom,_cameraTo,t);
        }
	protected:
		void _updateState(UpdateContext &context, DeviceContext &device) override
		{
            const bool a=vlr::Services::ActionMapper.control("RotateCameraLeft").matches(device);
            const bool e=vlr::Services::ActionMapper.control("RotateCameraRight").matches(device);
            if(a&&!_previousA) requestCameraTurn(-1);
            else if(e&&!_previousE) requestCameraTurn(1);
            _previousA=a; _previousE=e;
            advanceCamera(std::chrono::duration<float>(context.deltaTime).count());
            if(_controller) _controller->sampleInput(device,_cameraYaw);
			const bool toggle = vlr::Services::ActionMapper.control("ToggleCameraMode").matches(device);
			if (toggle && !_previousF)
			{
				_firstPerson = !_firstPerson;
				if (_firstPerson)
				{
					_playerRenderer->deactivate();
				}
				else
				{
					_playerRenderer->activate();
				}
			}
			_previousF = toggle;
			_accumulator += (std::min)(context.deltaTime, std::chrono::duration_cast<Clock::duration>(MaximumFrame));
			while (_accumulator >= FixedTick)
			{
				tick(context.profiler);
				_accumulator -= FixedTick;
			}
			camera();
		}

	public:
#ifdef VLR_ENABLE_MACROS
        void advanceForTest(Profiler &profiler, const Vector3 &direction)
        {
            advanceCamera(std::chrono::duration<float>(FixedTick).count());
            if(_controller) _controller->requestMovement(direction,_cameraYaw);
            tick(profiler);
            camera();
        }

        void placePlayer(const Vector3 &position)
        {
            _locomotion->reset();
            _player->transform().place(position);
            if(_world->loadAround(static_cast<int>(std::floor(position.x)),static_cast<int>(std::floor(position.z)))) bindChunks();
            if(!_locomotion->occupy(position)) throw std::runtime_error("Teleport target is not a free navigation surface");
            camera();
        }

        void turnCameraForTest(int direction) {requestCameraTurn(direction);}
        float cameraYawDegrees() const {return _cameraYaw*180.f/std::numbers::pi_v<float>;}
        Vector3 playerPosition() const { return _player->transform().position(); }
        void setCaptureCamera(const Vector3 &eye, const Vector3 &target)
        {
            _camera.transform().place(eye);
            _camera.transform().setRotation(Quaternion::lookAt(eye, target));
        }
        void refreshScene() { _engine.refreshRenderSnapshot(); }
#endif

		explicit WorldWidget(Widget *parent, const std::string &isolatedShape = {}, const std::filesystem::path& worldConfig="resources/config/world.json") :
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

            if (!isolatedShape.empty())
            {
                _atlas = Image::open("resources/texture/atlas.png");
                Material::Builder material;
                material.add("albedo", _atlas, Texture::Section::fromPixels(_atlas.size(), {0, 0}, {16, 16}));
                spk::Voxel::Palette::Builder palette;
                palette.setMaterial("grass", material.build());
                _palette = palette.build();
                spk::Voxel::Shape::Builder shapes;
                shapes.addFromJSON(JSON::Value::loadFromFile("assets/" + isolatedShape + ".json"));
                const auto shape = shapes.build();
                spk::Voxel::Definition::SlotMapping mapping;
                for (const auto &slot : shape.slots())
                    mapping.emplace(slot.name, spk::Voxel::Definition::Slot{"grass", 1.0f});
                spk::Voxel::Definition::Registry::Builder registry;
                registry.add(1, spk::Voxel::Definition(shape, std::move(mapping)));
                const auto definitions = registry.build();
                spk::Voxel::Volume::Builder volume({1,1,1});
                volume.bind(definitions);
                volume.set({0,0,0}, 1);
                auto voxel = std::make_unique<Entity3D>("isolated voxel");
                voxel->transform().place({-0.5f,-0.5f,-0.5f});
                auto &renderer = voxel->addComponent<spk::Voxel::Renderer>();
                renderer.bind(spk::Voxel::Mesher().bake(volume.build(), definitions));
                renderer.bind(_palette);
                _engine.addEntity(voxel.get());
                _objects.push_back(std::move(voxel));
                setGeometry(parent ? parent->geometry() : Rect2D{.anchor = {0,0}, .size = Resolution});
                _viewport.setGeometry(geometry().atOrigin());
                _viewport.setEngine(&_engine);
                _viewport.activate();
                activate();
                return;
            }
            _skyTexture=std::make_unique<DaylightSky>();
            auto& sky=_skyEntity.addComponent<spk::Skybox>();
            _skyTexture->bind(sky);
            _engine.addEntity(&_skyEntity);
			terrain(worldConfig);
            const Vector3 spawn{Spawn.x,0.f,std::min(Spawn.z,static_cast<float>(_world->configuration().size.y)-.5f)};
			_player = &add("player", spawn, Geometry::Primitives::capsule({0,1,0}, 0.35f, 0.65f), {0.05f, 0.4f, 1});
			_controller = &_player->addBehaviour<vlr::PlayerController>();
			_controller->activate();
			_locomotion=&_player->addBehaviour<vlr::PlayerLocomotion>(*_world);
            _locomotion->activate();
			_playerRenderer = _player->getComponent<ColorMesh3DRenderer>();
            if(!_locomotion->occupy(spawn)) throw std::runtime_error("Invalid player spawn");
            const Vector3 npcPosition{4.5f,0.f,6.5f};
            if(const auto* cell=_world->surfaceAt(npcPosition);cell && _world->occupancy().reserve(cell->coordinate,2))
                add("NPC",npcPosition,Geometry::Primitives::capsule({0,1,0},.35f,.65f),{.85f,.55f,.15f});
			camera();
			setGeometry(parent ? parent->geometry() : Rect2D{.anchor = {0, 0}, .size = Resolution});
			_viewport.setGeometry(geometry().atOrigin());
			_viewport.setEngine(&_engine);
			_viewport.activate();
			_debug = std::make_unique<vlr::WorldDebugScreen>(this, _player->transform(), *_locomotion, *_world);
			_debug->setGeometry(geometry().atOrigin());
			_shortcuts.bind("ToggleDebugScreen", [] { vlr::Services::EventCenter::ToggleDebugMode.trigger(); });
			activate();
		}
	};
}
