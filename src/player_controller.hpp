#pragma once
#include "camera_holder.hpp"
#include "engine/behaviour3d.hpp"
#include "engine/transform3d.hpp"
#include "services/action_mapper.hpp"
#include "services/event_center.hpp"
#include <algorithm>
#include <chrono>
#include <numbers>

namespace vlr
{
	class PlayerController final : public spk::Behaviour3D
	{
	public:
		enum class CameraOrientation
		{
			North,
			West,
			South,
			East
		};

	private:
		using Duration = std::chrono::steady_clock::duration;
		enum class CameraTurn
		{
			Left = -1,
			None = 0,
			Right = 1
		};

		static constexpr auto CameraTurnDuration = std::chrono::milliseconds(500);
		static constexpr float QuarterTurn = std::numbers::pi_v<float> / 2.f;

		CameraHolder &_cameraHolder;

		CameraOrientation _orientation = CameraOrientation::North;
		CameraTurn _turn = CameraTurn::None;
		Duration _turnElapsed{};
		float _settledYaw = 0.f;
		bool _previousLeft = false;
		bool _previousRight = false;
		bool _previousToggle = false;

		[[nodiscard]] static CameraOrientation turned(CameraOrientation orientation, CameraTurn turn) noexcept
		{
			return static_cast<CameraOrientation>((static_cast<int>(orientation) + static_cast<int>(turn) + 4) % 4);
		}
		void requestCameraTurn(CameraTurn turn)
		{
			if (_turn == CameraTurn::None)
			{
				_turn = turn;
				_turnElapsed = Duration::zero();
			}
		}
		void advanceCamera(Duration delta)
		{
			if (_turn == CameraTurn::None || delta <= Duration::zero())
			{
				return;
			}
			const Duration duration = CameraTurnDuration;
			_turnElapsed += std::min(delta, duration - _turnElapsed);
			if (_turnElapsed == duration)
			{
				_orientation = turned(_orientation, _turn);
				_settledYaw += static_cast<int>(_turn) * QuarterTurn;
				_turn = CameraTurn::None;
			}
			_cameraHolder.transform().setRotation(spk::Quaternion::fromAxisAngle({0, 1, 0}, cameraYaw() * 180.f / std::numbers::pi_v<float>));
		}

	public:
		explicit PlayerController(CameraHolder &cameraHolder) :
			spk::Behaviour3D("Player controller"),
			_cameraHolder(cameraHolder)
		{
		}
		[[nodiscard]] CameraOrientation cameraOrientation() const noexcept
		{
			return _turn != CameraTurn::None && _turnElapsed >= CameraTurnDuration / 2 ? turned(_orientation, _turn) : _orientation;
		}
		[[nodiscard]] float cameraYaw() const noexcept
		{
			if (_turn == CameraTurn::None)
			{
				return _settledYaw;
			}
			const float progress = std::chrono::duration<float>(_turnElapsed).count() / std::chrono::duration<float>(CameraTurnDuration).count();
			const float t = progress * progress * (3.f - 2.f * progress);
			return _settledYaw + static_cast<int>(_turn) * QuarterTurn * t;
		}
		[[nodiscard]] bool firstPerson() const noexcept
		{
			return _cameraHolder.firstPerson();
		}
		void sampleInput(const spk::DeviceContext &device, Duration delta)
		{
			if (!isActive())
			{
				return;
			}
#ifdef VLR_ENABLE_MACROS
			_cameraHolder.restoreCaptureCamera();
#endif
			const auto pressed = [&](const char *name) {
				return Services::ActionMapper.control(name).matches(device);
			};
			const bool left = pressed("RotateCameraLeft");
			const bool right = pressed("RotateCameraRight");
			if (left && !_previousLeft)
			{
				requestCameraTurn(CameraTurn::Left);
			}
			else if (right && !_previousRight)
			{
				requestCameraTurn(CameraTurn::Right);
			}
			_previousLeft = left;
			_previousRight = right;
			advanceCamera(delta);

			const bool toggle = pressed("ToggleCameraMode");
			if (toggle && !_previousToggle)
			{
				_cameraHolder.setFirstPerson(!_cameraHolder.firstPerson());
			}
			_previousToggle = toggle;

			const auto value = [&](const char *name) {
				return pressed(name) ? 1.f : 0.f;
			};
			requestMovement({value("MoveRight") - value("MoveLeft"), 0.f, value("MoveBack") - value("MoveForward")});
		}
		void requestMovement(spk::Vector3 direction)
		{
			if (!isActive())
			{
				return;
			}
			// Keep grid requests cardinal; horizontal input takes priority.
			if (direction.x != 0.f && direction.z != 0.f)
			{
				direction.z = 0.f;
			}
			switch (cameraOrientation())
			{
			case CameraOrientation::North:
				break;
			case CameraOrientation::West:
				direction = {direction.z, 0.f, -direction.x};
				break;
			case CameraOrientation::South:
				direction = {-direction.x, 0.f, -direction.z};
				break;
			case CameraOrientation::East:
				direction = {-direction.z, 0.f, direction.x};
				break;
			}
			Services::EventCenter::EntityMovementRequested.trigger(owner(), direction);
		}
	};
}
