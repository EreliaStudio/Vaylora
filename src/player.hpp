#pragma once
#include "camera_holder.hpp"
#include "entity.hpp"
#include "player_controller.hpp"
#include "world/world_observer.hpp"

namespace vlr
{
	class Player : public Entity
	{
		CameraHolder _cameraHolder;
		PlayerController &_controller;
		spk::World::WorldObserver &_worldObserver;

	public:
		Player(const std::string &name, Movement::Duration moveSpeed, float height = 2.f) :
			Entity(name, moveSpeed, height),
			_cameraHolder(*this),
			_controller(addBehaviour<PlayerController>(_cameraHolder)),
			_worldObserver(addComponent<spk::World::WorldObserver>())
		{
			_cameraHolder.activate();
			_controller.activate();
			_worldObserver.activate();
		}
		[[nodiscard]] spk::World::WorldObserver &worldObserver() noexcept
		{
			return _worldObserver;
		}
		[[nodiscard]] const spk::World::WorldObserver &worldObserver() const noexcept
		{
			return _worldObserver;
		}
		[[nodiscard]] CameraHolder &cameraHolder() noexcept
		{
			return _cameraHolder;
		}
		[[nodiscard]] const CameraHolder &cameraHolder() const noexcept
		{
			return _cameraHolder;
		}
		[[nodiscard]] spk::CameraComponent3D &camera() noexcept
		{
			return _cameraHolder.camera();
		}
		[[nodiscard]] const spk::CameraComponent3D &camera() const noexcept
		{
			return _cameraHolder.camera();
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
