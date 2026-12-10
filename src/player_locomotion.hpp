#pragma once
#include "core/context/update_context.hpp"
#include "engine/behaviour3d.hpp"
#include "movement/grid_movement.hpp"
#include "services/event_center.hpp"
#include "world/world.hpp"
#include <algorithm>
#include <chrono>
#include <cmath>

namespace vlr
{
	class PlayerLocomotion final : public spk::Behaviour3D
	{
		World &_world;
		OccupancyRegistry::EntityId _entity;
		GridMovement _movementState;
		spk::Vector3 _start{}, _target{}, _requestedDirection{};
		float _edgeHeight = 0.f;
		spk::ContractProvider<const spk::Vector3 &>::Contract _movement;

		bool startStep()
		{
			if (_requestedDirection == spk::Vector3{})
			{
				return false;
			}
			const int dx = _requestedDirection.x > .5f ? 1 : (_requestedDirection.x < -.5f ? -1 : 0);
			const int dz = _requestedDirection.z > .5f ? 1 : (_requestedDirection.z < -.5f ? -1 : 0);
			_start = owner()->transform().position();
			const auto route = _world.route(_start, dx, dz, _entity);
			if (!route || !_world.occupancy().reserve(route->to, _entity))
			{
				Services::EventCenter::PlayerMovementRejected.trigger(_start + _requestedDirection);
				return false;
			}
			_target = route->destination;
			_edgeHeight = route->edgeHeight;
			_movementState.start(route->from, route->to);
			Services::EventCenter::PlayerMovementStarted.trigger(_target);
			return true;
		}

	protected:
		void _updateState(spk::UpdateContext &context) override
		{
			auto remaining = context.deltaTime;
			while (remaining > GridMovement::Duration::zero())
			{
				if (!_movementState.isMoving() && !startStep())
				{
					break;
				}
				remaining = _movementState.advance(remaining);
				const float t = _movementState.progress();
				// Keep the visual feet on the sampled shared boundary of the two voxels.
				const float y = t <= .5f ? std::lerp(_start.y, _edgeHeight, t * 2.f) : std::lerp(_edgeHeight, _target.y, (t - .5f) * 2.f);
				owner()->transform().place({std::lerp(_start.x, _target.x, t), y, std::lerp(_start.z, _target.z, t)});
				if (!_movementState.isMoving())
				{
					owner()->transform().place(_target);
					_world.occupancy().release(_movementState.sourceCell(), _entity);
					Services::EventCenter::PlayerMovementFinished.trigger(_target);
				}
			}
		}

	public:
		bool moving() const noexcept
		{
			return _movementState.isMoving();
		}
		[[nodiscard]] GridMovement::Duration moveSpeed() const noexcept
		{
			return _movementState.moveSpeed();
		}
		void setMoveSpeed(GridMovement::Duration duration)
		{
			_movementState.setMoveSpeed(duration);
		}
		void reset() noexcept
		{
			_requestedDirection = {};
			_movementState.reset();
			_world.occupancy().releaseAll(_entity);
		}
		bool occupy(const spk::Vector3 &position)
		{
			const auto *cell = _world.surfaceAt(position);
			return cell && _world.occupancy().reserve(cell->coordinate, _entity);
		}
		explicit PlayerLocomotion(World &world, GridMovement::Duration moveSpeed, OccupancyRegistry::EntityId entity = 1) :
			spk::Behaviour3D("Player locomotion"),
			_world(world),
			_entity(entity),
			_movementState(moveSpeed)
		{
			_movement = Services::EventCenter::RequestPlayerMovement.subscribe([this](const spk::Vector3 &direction) {
				_requestedDirection = isActive() ? direction : spk::Vector3{};
			});
		}
	};
}
