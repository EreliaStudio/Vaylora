#pragma once
#include "core/context/update_context.hpp"
#include "debug_screen.hpp"
#include "engine/transform3d.hpp"
#include "player.hpp"
#include "services/event_center.hpp"
#include "services/translator.hpp"
#include "world/world.hpp"
#include <chrono>
#include <cmath>
#include <string>
namespace vlr
{
	class WorldDebugScreen final : public DebugScreen
	{
		Services::EventCenter::ToggleDebugModeContract _toggle;
		Services::EventCenter::EntityMovementRequestedContract _movementRequest;
		Services::EventCenter::EntityMovementRejectedContract _movementRejected;
		Services::EventCenter::EntityMovementStartedContract _movementStarted;
		Services::EventCenter::EntityMovementFinishedContract _movementFinished;
		Player &_player;
		const World &_world;
		spk::Transform3D::OnEditionContract _transformContract;
		std::chrono::steady_clock::time_point _last{};
		std::size_t _renders = 0;
		std::size_t _updates = 0;
		void vector(unsigned column, unsigned row, const char *name, const spk::Vector3 &v)
		{
			setEntry(column, row, Services::Translator.translate("debug.axis", Services::Translator.translate(name), "X", v.x));
			setEntry(column, row + 1, Services::Translator.translate("debug.axis", Services::Translator.translate(name), "Y", v.y));
			setEntry(column, row + 2, Services::Translator.translate("debug.axis", Services::Translator.translate(name), "Z", v.z));
		}
		void pose()
		{
			vector(0, 1, "debug.position", _player.transform().position());
			vector(0, 4, "debug.rotation", _player.transform().eulerRotation());
			vector(0, 7, "debug.scale", _player.transform().scale());
		}
		void movementState()
		{
			setEntry(1, 1, Services::Translator.translate(_player.movement().moving() ? "debug.moving.yes" : "debug.moving.no"));
		}

	protected:
		void _updateState(spk::UpdateContext &context, spk::DeviceContext &) override
		{
			movementState();
			setEntry(3, 1, Services::Translator.translate("debug.chunks", _world.chunks().size()));
			const auto now = std::chrono::steady_clock::now();
			if (now - _last < std::chrono::seconds(1))
			{
				return;
			}
			const auto render = context.profiler.timeMeasurement(spk::Profiler::RenderFrameMeasurement).summary();
			const auto update = context.profiler.timeMeasurement(spk::Profiler::UpdateFrameMeasurement).summary();
			const auto elapsed = std::chrono::duration<double>(now - _last).count();
			if (_last.time_since_epoch().count() != 0 && render.nbSample >= _renders && update.nbSample >= _updates)
			{
				setEntry(2, 1, Services::Translator.translate("debug.fps", (render.nbSample - _renders) / elapsed));
				setEntry(2, 2, Services::Translator.translate("debug.ups", (update.nbSample - _updates) / elapsed));
			}
			_last = now;
			_renders = render.nbSample;
			_updates = update.nbSample;
			setEntry(2, 3, Services::Translator.translate("debug.render.avg", std::chrono::duration<double, std::milli>(render.average).count()));
			setEntry(2, 4, Services::Translator.translate("debug.update.avg", std::chrono::duration<double, std::milli>(update.average).count()));
		}

	public:
		WorldDebugScreen(spk::Widget *parent, Player &player, const World &world) :
			DebugScreen(parent),
			_player(player),
			_world(world)
		{
			_toggle = Services::EventCenter::ToggleDebugMode.subscribe([this] {
				toggleVisibility();
			});
			_movementRequest = Services::EventCenter::EntityMovementRequested.subscribe([this](spk::Entity3D *entity, spk::Vector3 direction) {
				if (entity != &_player)
				{
					return;
				}
				if (direction == spk::Vector3{})
				{
					setEntry(3, 2, "Deplacement demande : aucun");
					return;
				}
				const auto p = _player.transform().position();
				const int x = static_cast<int>(std::floor(p.x + direction.x));
				const int z = static_cast<int>(std::floor(p.z + direction.z));
				setEntry(3, 2, "Deplacement demande : (" + std::to_string(x) + ", " + std::to_string(z) + ")");
			});
			const auto showMovement = [this](const char *status, const spk::Vector3Int &cell) {
				setEntry(3, 2, std::string("Deplacement ") + status + " : (" + std::to_string(cell.x) + ", " + std::to_string(cell.y) + ", " + std::to_string(cell.z) + ")");
			};
			_movementStarted = Services::EventCenter::EntityMovementStarted.subscribe([this, showMovement](Movement::Event movement) {
				if (movement.entity == &_player)
				{
					showMovement("en cours", movement.destination);
				}
			});
			_movementFinished = Services::EventCenter::EntityMovementFinished.subscribe([this, showMovement](Movement::Event movement) {
				if (movement.entity == &_player)
				{
					showMovement("fini", movement.destination);
				}
			});
			_movementRejected = Services::EventCenter::EntityMovementRejected.subscribe([this, showMovement](spk::Entity3D *entity, spk::Vector3 position) {
				if (entity == &_player)
				{
					showMovement("refuse", {static_cast<int>(std::floor(position.x)), static_cast<int>(std::floor(position.y)), static_cast<int>(std::floor(position.z))});
				}
			});
			_transformContract = _player.transform().subscribeToEdition([this](const spk::Transform3D &) {
				if (isActive())
				{
					pose();
				}
			});
			setEntry(0, 0, Services::Translator.translate("debug.player"));
			setEntry(1, 0, Services::Translator.translate("debug.physics"));
			setEntry(2, 0, Services::Translator.translate("debug.engine"));
			setEntry(3, 0, Services::Translator.translate("debug.world"));
			setEntry(4, 0, Services::Translator.translate("debug.render"));
			setEntry(3, 1, Services::Translator.translate("debug.chunks", _world.chunks().size()));
			setEntry(3, 2, "Deplacement demande : aucun");
			setEntry(4, 1, Services::Translator.translate("debug.triangles"));
			setEntry(4, 2, Services::Translator.translate("debug.drawcalls"));
		}
		void toggleVisibility()
		{
			toggle();
			if (isActive())
			{
				pose();
				movementState();
				_last = {};
				setEntry(2, 1, Services::Translator.translate("debug.fps.pending"));
				setEntry(2, 2, Services::Translator.translate("debug.ups.pending"));
			}
		}
	};
}
