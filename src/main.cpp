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
#include "core/application.hpp"
#include "core/context/update_context.hpp"
#include "engine/physics_component3d.hpp"
#include "engine/physics_system3d.hpp"
#include "engine/transform3d.hpp"
#include "geometry/primitive_mesh.hpp"
#include "input/device_context.hpp"
#include "light/directional.hpp"
#include "mesh_preview.hpp"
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
#include <array>
#include <span>
#include "rendering/engine/camera_component3d.hpp"
#include "rendering/engine/color_mesh_3d_renderer.hpp"
#include "rendering/engine/engine.hpp"
#include "ui/widget/engine_widget.hpp"

namespace
{
	using namespace spk;
	using Clock = std::chrono::steady_clock;
	constexpr auto FixedTick = std::chrono::milliseconds(16);
	constexpr auto MaximumFrame = std::chrono::milliseconds(250);
	constexpr Vector3 Spawn{0, 0.8f, 6};
	constexpr Vector2UInt Resolution{960, 540};

	// Application-side control only. Sparkle supplies generic physics.
	class WorldWidget final : public Widget
	{
	private:
		Texture _atlas;
		Palette _palette;
		Engine _engine;
		Entity3D _camera{"camera"};
		Entity3D _light{"light"};
		std::vector<std::unique_ptr<Entity3D>> _objects;
		Entity3D *_player = nullptr;
		PhysicsComponent3D *_physics = nullptr;
		vlr::PlayerController *_controller = nullptr;
		ColorMesh3DRenderer *_playerRenderer = nullptr;
		EngineWidget _viewport;
		vlr::ShortcutCenter _shortcuts{this};
		std::unique_ptr<vlr::WorldDebugScreen> _debug;
		Clock::duration _accumulator{};
		Clock::duration _simulationTime{};
		bool _previousF = false;
		bool _firstPerson = false;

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

		Entity3D &box(const std::string &name, const Vector3 &position, const Vector3 &size, const RGB &color = {0.5f, 0.5f, 0.5f})
		{
			return add(name, position, Geometry::Primitives::box({}, size), color);
		}

		void terrain()
		{
			std::array<std::uint8_t, 16 * 16 * 4> pixels{};
			for (unsigned y = 0; y < 16; ++y)
				for (unsigned x = 0; x < 16; ++x)
				{
					const auto i = (y * 16 + x) * 4;
					const int shade = int((x * 17 + y * 31 + x * y * 7) % 23);
					const bool edge = x == 0 || y == 0;
					pixels[i] = edge ? 75 : 105 + shade;
					pixels[i + 1] = edge ? 91 : 135 + shade;
					pixels[i + 2] = edge ? 65 : 85 + shade;
					pixels[i + 3] = 255;
				}
			_atlas.setPixels(std::span<const std::uint8_t>(pixels), {16,16}, Texture::Format::RGBA);
			_atlas.validate();
			Material::Builder material;
			material.add("albedo", _atlas, Texture::Section::whole);
			Voxel::Palette::Builder palette;
			palette.setMaterial("grass", material.build());
			_palette = palette.build();
			Voxel::Shape::Builder shapes;
			shapes.addFromJSON(JSON::Value::loadFromFile("assets/cube.json"));
			const auto shape = shapes.build();
			Voxel::Definition::SlotMapping mapping;
			for (const auto &slot : shape.slots())
				mapping.emplace(slot.name, Voxel::Definition::Slot{"grass", 1.0f});
			Voxel::Definition::Registry::Builder registry;
			registry.add(1, Voxel::Definition(shape, std::move(mapping)));
			const auto definitions = registry.build();
			Voxel::Volume::Builder volume({20,1,20});
			volume.bind(definitions);
			for (int z = 0; z < 20; ++z)
				for (int x = 0; x < 20; ++x)
					volume.set({x,0,z}, 1);
			auto floor = std::make_unique<Entity3D>("voxel floor");
			floor->transform().place({-10,-1,-10});
			auto &renderer = floor->addComponent<Voxel::Renderer>();
			renderer.bind(Voxel::Mesher().bake(volume.build(), definitions));
			renderer.bind(_palette);
			_engine.addEntity(floor.get());
			_objects.push_back(std::move(floor));
			auto &solid = box("floor collision", {0,-0.5f,0}, {20,1,20});
			solid.getComponent<ColorMesh3DRenderer>()->deactivate();
		}

		void camera()
		{
			const auto position = _player->transform().position();
			const auto eye = position + (_firstPerson ? Vector3{0, 0.65f, 0} : Vector3{0, 7.0f, 9.0f});
			const auto target = position + (_firstPerson ? Vector3{0, 0.65f, -1} : Vector3{0, 0.4f, -1});
			_camera.transform().place(eye);
			_camera.transform().setRotation(Quaternion::lookAt(eye, target));
		}

		void tick(Profiler &profiler)
		{
			_simulationTime += FixedTick;
			UpdateContext fixed{_simulationTime, FixedTick, profiler};
			_engine.updateState(fixed);
			if (_player->transform().position().y < -8)
			{
				_player->transform().place(Spawn);
				_physics->setVelocity({});
			}
			_playerRenderer->setColor(_physics->isGrounded() ? RGB{0.12f, 0.84f, 0.24f} : RGB{0.05f, 0.4f, 1});
		}

	protected:
		void _updateState(UpdateContext &context, DeviceContext &device) override
		{
			_controller->sampleInput(device);
			const bool toggle = device.keyboard[Keyboard::F] == InputState::Down;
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
		explicit WorldWidget(Widget *parent) :
			Widget("Traversal showcase", parent),
			_viewport("World", this, EngineWidget::Type::Render | EngineWidget::Type::Draw)
		{
			_engine.addSystem<PhysicsSystem3D>();
			_engine.addSystem<Voxel::RenderingSystem>();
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

			terrain();
			box("wall", {0,1.5f,-3}, {4,3,1}, {0.62f,0.65f,0.69f});
			box("stair platform", {-6,0.75f,-6}, {4,1.5f,4}, {0.68f,0.51f,0.32f});
			for (int i=0; i<6; ++i)
			{
				const float h=0.25f*(i+1);
				box("step", {-6,h/2,-0.7f-0.6f*i}, {3,h,0.6f}, {0.72f,0.56f,0.36f});
			}
			box("ramp platform", {6,1,-6}, {4,2,4}, {0.35f,0.55f,0.65f});
			auto &ramp = box("45 degree ramp", {6,1,-3}, {3,0.2f,2.828427f}, {0.42f,0.65f,0.72f});
			ramp.transform().rotate({45,0,0});
			_player = &add("player", Spawn, Geometry::Primitives::capsule({}, 0.35f, 0.45f), {0.05f, 0.4f, 1});
			_physics = &_player->addComponent<PhysicsComponent3D>();
			_controller = &_player->addBehaviour<vlr::PlayerController>();
			_controller->activate();
			_player->addBehaviour<vlr::PlayerLocomotion>().activate();
			_playerRenderer = _player->getComponent<ColorMesh3DRenderer>();
			_physics->setGravityEnabled(true);
			_physics->setStepHeight(0.35f);
			_physics->setMaxSlopeAngle(50);
			camera();
			setGeometry(parent->geometry());
			_viewport.setGeometry(geometry().atOrigin());
			_viewport.setEngine(&_engine);
			_viewport.activate();
			_debug = std::make_unique<vlr::WorldDebugScreen>(this, _player->transform(), *_physics);
			_debug->setGeometry(geometry().atOrigin());
			_shortcuts.bind("ToggleDebugScreen", [] { vlr::Services::EventCenter::ToggleDebugMode.trigger(); });
			activate();
		}
	};
}

int main(int argc, char** argv)
{
	try
	{
		const auto bind=[](const char* name,spk::Keyboard::Key key){
            vlr::Services::ActionMapper.addControl(name,{{spk::ActionInput::Key{key,spk::InputState::Down}}});
        };
        bind("ToggleDebugScreen",spk::Keyboard::F7);
        bind("MoveForward",spk::Keyboard::Z);
        bind("MoveBack",spk::Keyboard::S);
        bind("MoveLeft",spk::Keyboard::Q);
        bind("MoveRight",spk::Keyboard::D);
        bind("Jump",spk::Keyboard::Space);
        spk::ArgumentParser arguments;
        arguments.setSynopsis("Vaylora [--config=path]");
        arguments.addOption({"config", 'c', "Configuration file", 1, "resources/config/config.json"});
        arguments.addOption({"help", 'h', "Show help"});
        arguments.parse(argc, argv);
        if (arguments.has("help")) { arguments.printHelp(); return EXIT_SUCCESS; }
        const auto& option = arguments.get("config");
        const std::filesystem::path configPath = option.values.empty()
            ? option.defaultValue.value_or("resources/config/config.json")
            : option.values.front();
        vlr::Configuration::InitializeDefault(configPath);
        const auto configuration = vlr::Configuration::load(configPath);
        vlr::Services::Translator.append(configuration.i18n);
        spk::Application application;
		auto &window = application.createWindow("character movement", {.title = vlr::Services::Translator.translate("window.title"), .area = {.anchor = {100, 100}, .size = Resolution}});
		WorldWidget showcase(&window.root());
		return application.run();
	} catch (const std::exception &error)
	{
		std::cerr << "Traversal showcase failed: " << error.what() << '\n';
		return EXIT_FAILURE;
	}
}
