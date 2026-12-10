#pragma once
#include "engine/system.hpp"
#include "movement/moving_entity.hpp"
#include "world/world.hpp"
#include <map>
#include <stdexcept>

namespace vlr
{
	// The system validates intent and owns all dynamic occupancy mutations.
	class MovementSystem final : public spk::System
	{
		struct Entry
		{
			spk::Vector3 direction{};
			spk::LifeCycle::DestructionContract destruction;
		};

		World &_world;
		std::map<spk::Entity3D *, Entry> _entities;
		spk::ContractProvider<spk::Entity3D *, spk::Vector3>::Contract _requested;
		spk::ContractProvider<spk::Entity3D *>::Contract _ready;
		spk::ContractProvider<EntityMovement>::Contract _started, _finished;

		void validateAndStart(spk::Entity3D *entity)
		{
			const auto it = _entities.find(entity);
			if (!isActive() || it == _entities.end() || it->second.direction == spk::Vector3{})
			{
				return;
			}
			auto *movement = entity->getBehaviour<MovingEntity>();
			if (!movement || !movement->isActive() || movement->moving())
			{
				return;
			}
			const auto direction = it->second.direction;
			const auto position = entity->transform().position();
			const bool cardinal = direction.y == 0.f && ((std::abs(direction.x) == 1.f && direction.z == 0.f) || (std::abs(direction.z) == 1.f && direction.x == 0.f));
			if (cardinal)
			{
				const auto route = _world.route(position, static_cast<int>(direction.x), static_cast<int>(direction.z), entity);
				if (route && _world.occupancy().occupant(route->from) == entity)
				{
					movement->start(route->from, route->to, route->destination, route->edgeHeight);
					return;
				}
			}
			Services::EventCenter::EntityMovementRejected.trigger(entity, position + direction);
		}

		void releaseEntity(spk::Entity3D *entity)
		{
			_world._occupancy.releaseAll(entity);
			_entities.erase(entity);
		}

	public:
		explicit MovementSystem(World &world) :
			spk::System("Grid movement system"),
			_world(world)
		{
			_requested = Services::EventCenter::EntityMovementRequested.subscribe([this](spk::Entity3D *entity, spk::Vector3 direction) {
				if (const auto it = _entities.find(entity); it != _entities.end())
				{
					it->second.direction = direction;
				}
			});
			_ready = Services::EventCenter::EntityMovementReady.subscribe([this](spk::Entity3D *entity) {
				validateAndStart(entity);
			});
			_started = Services::EventCenter::EntityMovementStarted.subscribe([this](EntityMovement movement) {
				if (_entities.contains(movement.entity))
				{
					if (_world.occupancy().occupant(movement.source) != movement.entity || !_world._occupancy.reserve(movement.destination, movement.entity))
					{
						throw std::logic_error("Invalid movement reservation");
					}
				}
			});
			_finished = Services::EventCenter::EntityMovementFinished.subscribe([this](EntityMovement movement) {
				if (_entities.contains(movement.entity))
				{
					_world._occupancy.release(movement.source, movement.entity);
				}
			});
		}

		bool place(spk::Entity3D &entity, const spk::Vector3 &position)
		{
			auto *movement = entity.getBehaviour<MovingEntity>();
			const auto *cell = _world.surfaceAt(position);
			if (!movement || !cell || !_world._occupancy.relocate(cell->coordinate, &entity))
			{
				return false;
			}
			auto [it, inserted] = _entities.try_emplace(&entity);
			if (inserted)
			{
				it->second.destruction = entity.subscribeToDestruction([this, pointer = &entity] {
					releaseEntity(pointer);
				});
			}
			it->second.direction = {};
			movement->reset();
			entity.transform().place(position);
			return true;
		}

		void remove(spk::Entity3D &entity)
		{
			if (auto *movement = entity.getBehaviour<MovingEntity>())
			{
				movement->reset();
			}
			releaseEntity(&entity);
		}
	};
}
