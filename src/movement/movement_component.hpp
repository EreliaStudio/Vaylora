#pragma once
#include "engine/component3d.hpp"
#include "engine/transform3d.hpp"
#include "movement/grid_movement.hpp"
#include "services/event_center.hpp"

namespace vlr
{
	class MovementSystem;

	class MovementComponent final : public spk::Component3D
	{
		friend class MovementSystem;
		GridMovement _movement;
		EntityMovement _event{};

		void start(const spk::Vector3Int &source, const spk::Vector3Int &destination, const spk::Vector3 &target)
		{
			_movement.start(owner()->transform().position(), target);
			_event = {owner(), source, destination};
			Services::EventCenter::EntityMovementStarted.triggerAll(_event);
		}

		void reset() noexcept
		{
			_movement.reset();
			_event = {};
		}

		GridMovement::Duration advance(GridMovement::Duration delta)
		{
			const auto remaining = _movement.advance(delta);
			owner()->transform().place(_movement.position());
			if (!_movement.isMoving())
			{
				Services::EventCenter::EntityMovementFinished.triggerAll(_event);
			}
			return remaining;
		}

	public:
		explicit MovementComponent(GridMovement::Duration moveSpeed) :
			spk::Component3D("Movement component"),
			_movement(moveSpeed)
		{
		}
		[[nodiscard]] bool moving() const noexcept
		{
			return _movement.isMoving();
		}
		[[nodiscard]] GridMovement::Duration moveSpeed() const noexcept
		{
			return _movement.moveSpeed();
		}
		void setMoveSpeed(GridMovement::Duration duration)
		{
			_movement.setMoveSpeed(duration);
		}
	};
}
