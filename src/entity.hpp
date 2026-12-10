#pragma once
#include "engine/entity3d.hpp"
#include "movement/movement_component.hpp"
#include <string>

namespace vlr
{
	class Entity : public spk::Entity3D
	{
		MovementComponent &_movement;

	public:
		Entity(const std::string &name, MovementComponent::Duration moveSpeed, float height = 2.f) :
			spk::Entity3D(name),
			_movement(addComponent<MovementComponent>(moveSpeed, height))
		{
			_movement.activate();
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
