#pragma once
#include "engine/behaviour3d.hpp"
#include "engine/transform3d.hpp"
#include "rendering/engine/camera_component3d.hpp"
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

		spk::Entity3D _cameraPivot;
		spk::Entity3D _cameraEntity;
		spk::CameraComponent3D &_camera;
#ifdef VLR_ENABLE_MACROS
		bool _captureOverride = false;
#endif

		CameraOrientation _orientation = CameraOrientation::North;
		CameraTurn _turn = CameraTurn::None;
		Duration _turnElapsed{};
		float _settledYaw = 0.f;
		bool _previousLeft = false;
		bool _previousRight = false;
		bool _previousToggle = false;
		bool _firstPerson = false;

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
		void configureCamera()
		{
			const auto eye = _firstPerson ? spk::Vector3{0, .65f, 0} : spk::Vector3{0, 7.f, 9.f};
			const auto target = _firstPerson ? spk::Vector3{0, .65f, -1.f} : spk::Vector3{0, .4f, 0};
			_cameraEntity.transform().setPose(eye, spk::Quaternion::lookAt(eye, target));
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
			_cameraPivot.transform().setRotation(spk::Quaternion::fromAxisAngle({0, 1, 0}, cameraYaw() * 180.f / std::numbers::pi_v<float>));
		}

	public:
		explicit PlayerController(spk::Entity3D &player) :
			spk::Behaviour3D("Player controller"),
			_cameraPivot("Camera pivot", &player),
			_cameraEntity("Camera", &_cameraPivot),
			_camera(_cameraEntity.addComponent<spk::CameraComponent3D>())
		{
			_cameraPivot.activate();
			_cameraEntity.activate();
			_camera.activate();
			configureCamera();
		}
		[[nodiscard]] spk::CameraComponent3D &camera() noexcept
		{
			return _camera;
		}
		[[nodiscard]] const spk::CameraComponent3D &camera() const noexcept
		{
			return _camera;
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
			return _firstPerson;
		}
#ifdef VLR_ENABLE_MACROS
		void setCaptureCamera(const spk::Vector3 &eye, const spk::Vector3 &target)
		{
			const auto &pivot = _cameraPivot.transform();
			const auto localEye = pivot.inverseModelMatrix() * spk::Vector4{eye.x, eye.y, eye.z, 1.f};
			const auto worldRotation = spk::Quaternion::lookAt(eye, target);
			const auto localRotation = pivot.rotation(spk::ReferenceFrame::World).inversed() * worldRotation;
			_cameraEntity.transform().setPose({localEye.x, localEye.y, localEye.z}, localRotation);
			_captureOverride = true;
		}
		void restoreCaptureCamera()
		{
			if (_captureOverride)
			{
				configureCamera();
				_captureOverride = false;
			}
		}
#endif
		void sampleInput(const spk::DeviceContext &device, Duration delta)
		{
			if (!isActive())
			{
				return;
			}
#ifdef VLR_ENABLE_MACROS
			restoreCaptureCamera();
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
				_firstPerson = !_firstPerson;
				configureCamera();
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
