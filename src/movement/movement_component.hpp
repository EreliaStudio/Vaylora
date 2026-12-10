#pragma once
#include "engine/component3d.hpp"
#include "engine/transform3d.hpp"
#include "movement/grid_movement.hpp"
#include "services/event_center.hpp"
#include <cmath>

namespace vlr
{
	class MovementSystem;

	class MovementComponent final : public spk::Component3D
	{
		friend class MovementSystem;
		GridMovement _movement;
		spk::Vector3 _start{}, _target{};
		float _edgeHeight = 0.f;

		void start(const spk::Vector3Int &source, const spk::Vector3Int &destination, const spk::Vector3 &target, float edgeHeight)
		{
			_start = owner()->transform().position();
			_target = target;
			_edgeHeight = edgeHeight;
			_movement.start(source, destination);
			Services::EventCenter::EntityMovementStarted.triggerAll({owner(), source, destination});
		}

		void reset() noexcept
		{
			_movement.reset();
		}

		GridMovement::Duration advance(GridMovement::Duration delta)
		{
			const auto remaining = _movement.advance(delta);
			const float t = _movement.progress();
			const float y = t <= .5f ? std::lerp(_start.y, _edgeHeight, t * 2.f) : std::lerp(_edgeHeight, _target.y, (t - .5f) * 2.f);
			owner()->transform().place({std::lerp(_start.x, _target.x, t), y, std::lerp(_start.z, _target.z, t)});
			if (!_movement.isMoving())
			{
				Services::EventCenter::EntityMovementFinished.triggerAll({owner(), _movement.sourceCell(), _movement.targetCell()});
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
