#pragma once
#include "engine/component3d.hpp"
#include "engine/transform3d.hpp"
#include "services/event_center.hpp"
#include <algorithm>
#include <chrono>
#include <cmath>
#include <stdexcept>

namespace vlr
{
	class MovementSystem;

	class MovementComponent final : public spk::Component3D
	{
		friend class MovementSystem;

	public:
		using Duration = std::chrono::steady_clock::duration;

	private:
		spk::Vector3 _source{};
		spk::Vector3 _target{};
		Duration _moveSpeed{};
		const float _height;
		Duration _duration{};
		Duration _elapsed{};
		EntityMovement _event{};

		void start(const spk::Vector3Int &source, const spk::Vector3Int &destination, const spk::Vector3 &target)
		{
			if (moving())
			{
				throw std::logic_error("Entity is already moving");
			}
			_source = owner()->transform().position();
			_target = target;
			_duration = _moveSpeed;
			_elapsed = Duration::zero();
			_event = {owner(), source, destination};
			Services::EventCenter::EntityMovementStarted.triggerAll(_event);
		}

		void reset() noexcept
		{
			_duration = Duration::zero();
			_elapsed = Duration::zero();
			_event = {};
		}

		// Return unconsumed time so the system can authorize another step.
		Duration advance(Duration delta)
		{
			if (delta <= Duration::zero())
			{
				return Duration::zero();
			}
			if (!moving())
			{
				return delta;
			}
			const auto consumed = std::min(delta, _duration - _elapsed);
			_elapsed += consumed;
			owner()->transform().place(moving() ? spk::Vector3::lerp(_source, _target, progress()) : _target);
			if (!moving())
			{
				Services::EventCenter::EntityMovementFinished.triggerAll(_event);
			}
			return delta - consumed;
		}

	public:
		explicit MovementComponent(Duration moveSpeed, float height = 2.f) :
			spk::Component3D("Movement component"),
			_height(height)
		{
			if (!std::isfinite(_height) || _height <= 0.f)
			{
				throw std::invalid_argument("Entity height must be positive and finite");
			}
			setMoveSpeed(moveSpeed);
		}
		[[nodiscard]] bool moving() const noexcept
		{
			return _elapsed < _duration;
		}
		[[nodiscard]] float progress() const noexcept
		{
			return moving() ? static_cast<float>(static_cast<double>(_elapsed.count()) / static_cast<double>(_duration.count())) : 1.f;
		}
		[[nodiscard]] float height() const noexcept
		{
			return _height;
		}
		[[nodiscard]] Duration moveSpeed() const noexcept
		{
			return _moveSpeed;
		}
		// Duration of one cell transition; changes apply to the next step.
		void setMoveSpeed(Duration moveSpeed)
		{
			if (moveSpeed <= Duration::zero())
			{
				throw std::invalid_argument("Move speed must be positive");
			}
			_moveSpeed = moveSpeed;
		}
	};
}
