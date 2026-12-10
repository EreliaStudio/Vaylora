#pragma once
#include "engine/entity3d.hpp"
#include "movement/movement_component.hpp"
#include <cmath>
#include <stdexcept>
#include <string>

namespace vlr
{
	class Entity : public spk::Entity3D
	{
		const float _height;
		MovementComponent &_movement;

	public:
		Entity(const std::string &name, MovementComponent::Duration moveSpeed, float height = 2.f) :
			spk::Entity3D(name),
			_height(height),
			_movement(addComponent<MovementComponent>(moveSpeed))
		{
			if (!std::isfinite(_height) || _height <= 0.f)
			{
				throw std::invalid_argument("Entity height must be positive and finite");
			}
			_movement.activate();
		}
		[[nodiscard]] float height() const noexcept
		{
			return _height;
		}
		[[nodiscard]] MovementComponent &movement() noexcept
		{
			return _movement;
		}
		[[nodiscard]] const MovementComponent &movement() const noexcept
		{
			return _movement;
		}
	};
}
