#include "world_widget.hpp"
#include "services/event_center.hpp"
#include <numbers>

namespace vlr
{
	void WorldWidget::_onGeometryChange()
	{
		_viewport.setGeometry(geometry().atOrigin());
		if (_debug)
		{
			_debug->setGeometry(geometry().atOrigin());
		}
	}

	void WorldWidget::_updateState(spk::UpdateContext &context, spk::DeviceContext &device)
	{
#ifdef VLR_ENABLE_MACROS
		if (_inputOverride != nullptr)
		{
			const spk::DeviceContext input{*_inputOverride, _neutralMouse};
			_scene.updateState(context, input);
			return;
		}
#endif
		_scene.updateState(context, device);
	}

	WorldWidget::WorldWidget(spk::Widget *parent, const std::filesystem::path &worldConfig) :
		spk::Widget("Traversal showcase", parent),
		_scene(worldConfig),
		_viewport("World", this, spk::EngineWidget::Type::Render | spk::EngineWidget::Type::Draw)
	{
		setGeometry(parent ? parent->geometry() : spk::Rect2D{.anchor = {0, 0}, .size = Resolution});
		_viewport.setGeometry(geometry().atOrigin());
		_viewport.setEngine(&_scene.engine());
		_viewport.activate();
		_debug = std::make_unique<WorldDebugScreen>(this, _scene.player(), _scene.world());
		_debug->setGeometry(geometry().atOrigin());
		_shortcuts.bind("ToggleDebugScreen", [] {
			Services::EventCenter::ToggleDebugMode.trigger();
		});
		activate();
	}
#ifdef VLR_ENABLE_MACROS
	bool WorldWidget::ready() const noexcept
	{
		return _scene.ready();
	}

	void WorldWidget::requestTeleport(const spk::Vector3 &position)
	{
		_scene.requestTeleport(position);
	}

	bool WorldWidget::completeTeleport()
	{
		return _scene.completeTeleport();
	}

	void WorldWidget::cancelTeleport()
	{
		_scene.cancelTeleport();
	}

	void WorldWidget::setInputOverride(const spk::Keyboard *keyboard)
	{
		_inputOverride = keyboard;
		_shortcuts.setInputOverride(keyboard);
	}

	void WorldWidget::waitForInitialWorld()
	{
		_scene.waitForInitialWorld();
	}

	void WorldWidget::placePlayer(const spk::Vector3 &position)
	{
		_scene.placePlayer(position);
	}
	float WorldWidget::cameraYawDegrees() const
	{
		return _scene.player().controller().cameraYaw() * 180.f / std::numbers::pi_v<float>;
	}
	spk::Vector3 WorldWidget::playerPosition() const
	{
		return _scene.player().transform().position();
	}
	void WorldWidget::setCaptureCamera(const spk::Vector3 &eye, const spk::Vector3 &target)
	{
		_scene.player().cameraHolder().setCaptureCamera(eye, target);
	}
	void WorldWidget::refreshScene()
	{
		_scene.engine().refreshRenderSnapshot();
	}
#endif
}
