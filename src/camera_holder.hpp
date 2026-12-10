#pragma once
#include "engine/entity3d.hpp"
#include "engine/transform3d.hpp"
#include "rendering/engine/camera_component3d.hpp"

namespace vlr
{
	class CameraHolder final : public spk::Entity3D
	{
		spk::Entity3D _cameraEntity;
		spk::CameraComponent3D &_camera;
		bool _firstPerson = false;
#ifdef VLR_ENABLE_MACROS
		bool _captureOverride = false;
#endif

		void configureCamera()
		{
			const auto eye = _firstPerson ? spk::Vector3{0, .65f, 0} : spk::Vector3{0, 7.f, 9.f};
			const auto target = _firstPerson ? spk::Vector3{0, .65f, -1.f} : spk::Vector3{0, .4f, 0};
			_cameraEntity.transform().setPose(eye, spk::Quaternion::lookAt(eye, target));
		}

	public:
		explicit CameraHolder(spk::Entity3D &parent) :
			spk::Entity3D("Camera holder", &parent),
			_cameraEntity("Camera", this),
			_camera(_cameraEntity.addComponent<spk::CameraComponent3D>())
		{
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
		[[nodiscard]] bool firstPerson() const noexcept
		{
			return _firstPerson;
		}
		void setFirstPerson(bool firstPerson)
		{
			_firstPerson = firstPerson;
			configureCamera();
		}
#ifdef VLR_ENABLE_MACROS
		void setCaptureCamera(const spk::Vector3 &eye, const spk::Vector3 &target)
		{
			const auto &pivot = transform();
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
	};
}
