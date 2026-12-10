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
		std::chrono::duration<float> _duration{0}, _elapsed{0};
		bool _moving = false;

	public:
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
			return _moving ? std::clamp(_elapsed.count() / _duration.count(), 0.f, 1.f) : 1.f;
		}
		void start(spk::Vector3Int source, spk::Vector3Int target, std::chrono::duration<float> duration)
		{
			if (_moving || duration.count() <= 0.f)
			{
				throw std::invalid_argument("Invalid grid movement");
			}
			_source = source;
			_target = target;
			_duration = duration;
			_elapsed = std::chrono::duration<float>{0};
			_moving = true;
		}
		void reset() noexcept
		{
			_moving = false;
			_elapsed = _duration;
		}
		void advance(std::chrono::duration<float> delta) noexcept
		{
			if (!_moving || delta.count() <= 0.f)
			{
				return;
			}
			_elapsed += delta;
			if (_elapsed >= _duration)
			{
				_elapsed = _duration;
				_moving = false;
			}
		}
	};
}
