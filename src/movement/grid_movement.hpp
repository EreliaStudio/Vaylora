#pragma once
#include "math/vector3.hpp"
#include <algorithm>
#include <chrono>
#include <stdexcept>

namespace vlr
{
	class GridMovement
	{
		spk::Vector3Int _source{}, _target{};
		using Duration = std::chrono::steady_clock::duration;
		Duration _duration{}, _elapsed{};
		bool _moving = false;

	public:
		static constexpr auto TickDuration = std::chrono::milliseconds(16);
		static constexpr unsigned TicksPerStep = 16;
		static constexpr auto StepDuration = TickDuration * TicksPerStep;

		[[nodiscard]] bool isMoving() const noexcept
		{
			return _moving;
		}
		[[nodiscard]] const spk::Vector3Int &sourceCell() const noexcept
		{
			return _source;
		}
		[[nodiscard]] const spk::Vector3Int &targetCell() const noexcept
		{
			return _target;
		}
		[[nodiscard]] float progress() const noexcept
		{
			return _moving ? static_cast<float>(std::clamp(static_cast<double>(_elapsed.count()) / static_cast<double>(_duration.count()), 0.0, 1.0)) : 1.f;
		}
		void start(spk::Vector3Int source, spk::Vector3Int target, Duration duration)
		{
			if (_moving || duration <= Duration::zero())
			{
				throw std::invalid_argument("Invalid grid movement");
			}
			_source = source;
			_target = target;
			_duration = duration;
			_elapsed = Duration::zero();
			_moving = true;
		}
		void reset() noexcept
		{
			_moving = false;
			_elapsed = _duration;
		}
		void advance(Duration delta) noexcept
		{
			if (!_moving || delta <= Duration::zero())
			{
				return;
			}
			if (delta >= _duration - _elapsed)
			{
				_elapsed = _duration;
				_moving = false;
			}
			else
			{
				_elapsed += delta;
			}
		}
	};
}
