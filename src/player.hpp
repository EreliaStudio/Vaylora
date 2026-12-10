#pragma once
#include "entity.hpp"
#include "player_controller.hpp"

namespace vlr
{
	class Player : public Entity
	{
		PlayerController &_controller;

	public:
		Player(const std::string &name, MovementComponent::Duration moveSpeed) :
			Entity(name, moveSpeed),
			_controller(addBehaviour<PlayerController>())
		{
			_controller.activate();
		}
		[[nodiscard]] PlayerController &controller() noexcept
		{
			return _controller;
		}
		[[nodiscard]] const PlayerController &controller() const noexcept
		{
			return _controller;
		}
	};
}
