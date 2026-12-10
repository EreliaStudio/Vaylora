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
		spk::Entity3D _body;

	public:
		Entity(const std::string &name, Movement::Duration moveSpeed, float height = 2.f) :
			spk::Entity3D(name),
			_movementInfo(addComponent<Movement::Info>(moveSpeed, height)),
			_movement(addComponent<Movement::Component>(_movementInfo)),
			_body("Body", this)
		{
			_movementInfo.activate();
			_movement.activate();
			_body.activate();
		}
		[[nodiscard]] spk::Entity3D &body() noexcept
		{
			return _body;
		}
		[[nodiscard]] const spk::Entity3D &body() const noexcept
		{
			return _body;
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
