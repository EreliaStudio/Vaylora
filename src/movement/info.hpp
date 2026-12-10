#pragma once
#include "engine/component3d.hpp"
#include <chrono>
#include <cmath>
#include <stdexcept>

namespace vlr::Movement
{
	using Duration = std::chrono::steady_clock::duration;

	class Info final : public spk::Component3D
	{
		Duration _moveSpeed{};
		const float _height;

	public:
		explicit Info(Duration moveSpeed = std::chrono::milliseconds(250), float height = 2.f) :
			spk::Component3D("Movement info"),
			_height(height)
		{
			if (!std::isfinite(_height) || _height <= 0.f)
			{
				throw std::invalid_argument("Entity height must be positive and finite");
			}
			setMoveSpeed(moveSpeed);
		}
		[[nodiscard]] Duration moveSpeed() const noexcept
		{
			return _moveSpeed;
		}
		[[nodiscard]] float height() const noexcept
		{
			return _height;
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
