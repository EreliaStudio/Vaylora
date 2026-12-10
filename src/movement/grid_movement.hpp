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

		struct Endpoint
		{
			spk::Vector3Int cell;
			spk::Vector3 position;
		};

	private:
		Endpoint _source{}, _target{};
		float _edgeHeight = 0.f;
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
		[[nodiscard]] const Endpoint &source() const noexcept
		{
			return _source;
		}
		[[nodiscard]] const Endpoint &target() const noexcept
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
			const auto &start = _source.position;
			const auto &end = _target.position;
			const float y = t <= .5f ? std::lerp(start.y, _edgeHeight, t * 2.f) : std::lerp(_edgeHeight, end.y, (t - .5f) * 2.f);
			return {std::lerp(start.x, end.x, t), y, std::lerp(start.z, end.z, t)};
		}
		void start(const Endpoint &source, const Endpoint &target, float edgeHeight)
		{
			if (_moving)
			{
				throw std::invalid_argument("Invalid grid movement");
			}
			_source = source;
			_target = target;
			_edgeHeight = edgeHeight;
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
