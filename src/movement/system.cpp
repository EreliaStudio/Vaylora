#include "movement/system.hpp"
#include "core/context/update_context.hpp"
#include "exception.hpp"
#include "world/world.hpp"
#include <cmath>

namespace vlr::Movement
{
	bool System::_validateAndStart(spk::Entity3D &entity, Entry &entry)
	{
		if (entry.direction == spk::Vector3{})
		{
			return false;
		}
		const auto direction = entry.direction;
		const auto position = entity.transform().position();
		const bool cardinal = direction.y == 0.f && ((std::abs(direction.x) == 1.f && direction.z == 0.f) || (std::abs(direction.z) == 1.f && direction.x == 0.f));
		if (cardinal)
		{
			const auto route = _world.route(position, static_cast<int>(direction.x), static_cast<int>(direction.z), entry.movement.info().height(), &entity);
			if (route && _world.occupancy().occupant(route->from) == &entity)
			{
				entry.movement.start(route->from, route->to, route->destination);
				return true;
			}
		}
		Services::EventCenter::EntityMovementRejected.trigger(&entity, position + direction);
		return false;
	}

	void System::_releaseEntity(spk::Entity3D *entity)
	{
		_world._occupancy.releaseAll(entity);
		_entities.erase(entity);
	}

	void System::_updateState(spk::UpdateContext &context)
	{
		for (auto &[entity, entry] : _entities)
		{
			auto &movement = entry.movement;
			if (!entity->isEffectivelyActive() || !movement.isActive())
			{
				continue;
			}
			auto remaining = context.deltaTime;
			while (remaining > Duration::zero())
			{
				if (!movement.moving() && !_validateAndStart(*entity, entry))
				{
					break;
				}
				remaining = movement.advance(remaining);
			}
		}
	}

	System::System(World &world) :
		spk::System("Grid movement system"),
		_world(world)
	{
		_requested = Services::EventCenter::EntityMovementRequested.subscribe([this](spk::Entity3D *entity, spk::Vector3 direction) {
			if (const auto it = _entities.find(entity); it != _entities.end())
			{
				it->second.direction = direction;
			}
		});
		_started = Services::EventCenter::EntityMovementStarted.subscribe([this](Event movement) {
			if (_entities.contains(movement.entity))
			{
				if (_world.occupancy().occupant(movement.source) != movement.entity || !_world._occupancy.reserve(movement.destination, movement.entity))
				{
					throw spk::Exception("Invalid movement reservation");
				}
			}
		});
		_finished = Services::EventCenter::EntityMovementFinished.subscribe([this](Event movement) {
			if (_entities.contains(movement.entity))
			{
				_world._occupancy.release(movement.source, movement.entity);
			}
		});
	}

	System::~System() = default;

	bool System::place(spk::Entity3D &entity, const spk::Vector3 &position)
	{
		auto *movement = entity.getComponent<Component>();
		const auto *info = entity.getComponent<Info>();
		if (engine() == nullptr || entity.context() != engine() || movement == nullptr || info == nullptr || &movement->info() != info)
		{
			return false;
		}
		const auto cell = _world.surfaceAt(position, info->height());
		if (!cell || !_world._occupancy.available(*cell, &entity))
		{
			return false;
		}
		auto [it, inserted] = _entities.try_emplace(&entity, Entry{*movement, {}, {}, {}, {}});
		if (inserted)
		{
			try
			{
				it->second.destruction = entity.subscribeToDestruction([this, pointer = &entity] {
					_releaseEntity(pointer);
				});
				it->second.removal = entity.subscribeToComponentRemoval([this, pointer = &entity, movement, info](spk::Component &component) {
					if (&component == movement || &component == info)
					{
						movement->reset();
						_releaseEntity(pointer);
					}
				});
				it->second.context = entity.subscribeToContextEdition([this, pointer = &entity, movement](spk::EngineHeadless *const &, spk::EngineHeadless *const &next) {
					if (next != engine())
					{
						movement->reset();
						_releaseEntity(pointer);
					}
				});
				if (!_world._occupancy.relocate(*cell, &entity))
				{
					_releaseEntity(&entity);
					return false;
				}
			} catch (...)
			{
				_releaseEntity(&entity);
				throw;
			}
		}
		else if (!_world._occupancy.relocate(*cell, &entity))
		{
			return false;
		}
		it->second.direction = {};
		movement->reset();
		entity.transform().place(position);
		return true;
	}

	void System::remove(spk::Entity3D &entity)
	{
		if (const auto it = _entities.find(&entity); it != _entities.end())
		{
			it->second.movement.reset();
			_releaseEntity(&entity);
		}
	}
}
