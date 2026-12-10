#pragma once
#include "math/vector3.hpp"
#include <algorithm>
#include <chrono>
#include <cmath>
#include <stdexcept>

namespace vlr
{
	class GridMovement
	{
	public:
		using Duration = std::chrono::steady_clock::duration;

	private:
		spk::Vector3 _source{}, _target{};
		Duration _moveSpeed{}, _duration{}, _elapsed{};
		bool _moving = false;

	public:
		explicit GridMovement(Duration moveSpeed)
		{
			setMoveSpeed(moveSpeed);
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
		[[nodiscard]] Duration moveSpeed() const noexcept
		{
			return _moveSpeed;
		}

		[[nodiscard]] bool isMoving() const noexcept
		{
			return _moving;
		}
		[[nodiscard]] const spk::Vector3 &source() const noexcept
		{
			return _source;
		}
		[[nodiscard]] const spk::Vector3 &target() const noexcept
		{
			return _target;
		}
		[[nodiscard]] float progress() const noexcept
		{
			return _moving ? static_cast<float>(std::clamp(static_cast<double>(_elapsed.count()) / static_cast<double>(_duration.count()), 0.0, 1.0)) : 1.f;
		}
		[[nodiscard]] spk::Vector3 position() const noexcept
		{
			const float t = progress();
			return {std::lerp(_source.x, _target.x, t), std::lerp(_source.y, _target.y, t), std::lerp(_source.z, _target.z, t)};
		}
		void start(const spk::Vector3 &source, const spk::Vector3 &target)
		{
			if (_moving)
			{
				throw std::invalid_argument("Invalid grid movement");
			}
			_source = source;
			_target = target;
			_duration = _moveSpeed;
			_elapsed = Duration::zero();
			_moving = true;
		}
		void reset() noexcept
		{
			_moving = false;
			_elapsed = _duration;
		}
		// Return the unconsumed portion so the caller can continue into the next cell.
		Duration advance(Duration delta) noexcept
		{
			if (delta <= Duration::zero())
			{
				return Duration::zero();
			}
			if (!_moving)
			{
				return delta;
			}
			const auto consumed = std::min(delta, _duration - _elapsed);
			_elapsed += consumed;
			_moving = _elapsed < _duration;
			return delta - consumed;
		}
	};
}
