#pragma once
#include "engine/entity3d.hpp"
#include "movement/component.hpp"
#include <string>

namespace vlr
{
	class Entity : public spk::Entity3D
	{
		Movement::Info &_movementInfo;
		Movement::Component &_movement;

	public:
		Entity(const std::string &name, Movement::Duration moveSpeed, float height = 2.f) :
			spk::Entity3D(name),
			_movementInfo(addComponent<Movement::Info>(moveSpeed, height)),
			_movement(addComponent<Movement::Component>(_movementInfo))
		{
			_movementInfo.activate();
			_movement.activate();
		}
		[[nodiscard]] Movement::Info &movementInfo() noexcept
		{
			return _movementInfo;
		}
		[[nodiscard]] const Movement::Info &movementInfo() const noexcept
		{
			return _movementInfo;
		}
		[[nodiscard]] Movement::Component &movement() noexcept
		{
			return _movement;
		}
		[[nodiscard]] const Movement::Component &movement() const noexcept
		{
			return _movement;
		}
	};
}
