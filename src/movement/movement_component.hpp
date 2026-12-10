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

		void start(const spk::Vector3Int &source, const spk::Vector3Int &destination, const spk::Vector3 &target, float edgeHeight)
		{
			_movement.start({source, owner()->transform().position()}, {destination, target}, edgeHeight);
			Services::EventCenter::EntityMovementStarted.triggerAll({owner(), source, destination});
		}

		void reset() noexcept
		{
			_movement.reset();
		}

		GridMovement::Duration advance(GridMovement::Duration delta)
		{
			const auto remaining = _movement.advance(delta);
			owner()->transform().place(_movement.position());
			if (!_movement.isMoving())
			{
				Services::EventCenter::EntityMovementFinished.triggerAll({owner(), _movement.source().cell, _movement.target().cell});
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
