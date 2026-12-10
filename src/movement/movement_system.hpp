#pragma once
#include "core/context/update_context.hpp"
#include "engine/system.hpp"
#include "entity.hpp"
#include "world/world.hpp"
#include <cmath>
#include <map>
#include <stdexcept>

namespace vlr
{
	// The system validates intent and owns all dynamic occupancy mutations.
	class MovementSystem final : public spk::System
	{
		struct Entry
		{
			Entity &entity;
			spk::Vector3 direction{};
			spk::LifeCycle::DestructionContract destruction;
		};

		World &_world;
		std::map<spk::Entity3D *, Entry> _entities;
		Services::EventCenter::EntityMovementRequestedContract _requested;
		Services::EventCenter::EntityMovementStartedContract _started;
		Services::EventCenter::EntityMovementFinishedContract _finished;

		bool validateAndStart(Entry &entry)
		{
			if (entry.direction == spk::Vector3{})
			{
				return false;
			}
			auto &entity = entry.entity;
			const auto direction = entry.direction;
			const auto position = entity.transform().position();
			const bool cardinal = direction.y == 0.f && ((std::abs(direction.x) == 1.f && direction.z == 0.f) || (std::abs(direction.z) == 1.f && direction.x == 0.f));
			if (cardinal)
			{
				const auto route = _world.route(position, static_cast<int>(direction.x), static_cast<int>(direction.z), entity.movement().height(), &entity);
				if (route && _world.occupancy().occupant(route->from) == &entity)
				{
					entity.movement().start(route->from, route->to, route->destination);
					return true;
				}
			}
			Services::EventCenter::EntityMovementRejected.trigger(&entity, position + direction);
			return false;
		}

		void releaseEntity(spk::Entity3D *entity)
		{
			_world._occupancy.releaseAll(entity);
			_entities.erase(entity);
		}

	protected:
		void _updateState(spk::UpdateContext &context) override
		{
			for (auto &[pointer, entry] : _entities)
			{
				auto &movement = entry.entity.movement();
				if (!entry.entity.isEffectivelyActive() || !movement.isActive())
				{
					continue;
				}
				auto remaining = context.deltaTime;
				while (remaining > MovementComponent::Duration::zero())
				{
					if (!movement.moving() && !validateAndStart(entry))
					{
						break;
					}
					remaining = movement.advance(remaining);
				}
			}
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

		bool place(Entity &entity, const spk::Vector3 &position)
		{
			const auto cell = _world.surfaceAt(position, entity.movement().height());
			if (!cell || !_world._occupancy.relocate(*cell, &entity))
			{
				return false;
			}
			auto [it, inserted] = _entities.try_emplace(&entity, Entry{entity, {}, {}});
			if (inserted)
			{
				it->second.destruction = entity.subscribeToDestruction([this, pointer = &entity] {
					releaseEntity(pointer);
				});
			}
			it->second.direction = {};
			entity.movement().reset();
			entity.transform().place(position);
			return true;
		}

		void remove(Entity &entity)
		{
			entity.movement().reset();
			releaseEntity(&entity);
		}
	};
}
