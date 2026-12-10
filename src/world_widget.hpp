#pragma once
#include "shortcut_center.hpp"
#ifdef VLR_ENABLE_MACROS
#	include "input/device_context.hpp"
#endif
#include "ui/widget/engine_widget.hpp"
#include "world_debug_screen.hpp"
#include "world_scene.hpp"
#include <filesystem>
#include <memory>

namespace vlr
{
	class WorldWidget final : public spk::Widget
	{
		WorldScene _scene;
		spk::EngineWidget _viewport;
		ShortcutCenter _shortcuts{this};
		std::unique_ptr<WorldDebugScreen> _debug;
#ifdef VLR_ENABLE_MACROS
		const spk::Keyboard *_inputOverride = nullptr;
		spk::Mouse _neutralMouse;
#endif

	protected:
		void _onGeometryChange() override;
		void _updateState(spk::UpdateContext &context, spk::DeviceContext &device) override;

	public:
		explicit WorldWidget(spk::Widget *parent, const std::filesystem::path &worldConfig = "resources/config/world.json");
#ifdef VLR_ENABLE_MACROS
		[[nodiscard]] bool ready() const noexcept;
		void requestTeleport(const spk::Vector3 &position);
		[[nodiscard]] bool completeTeleport();
		void cancelTeleport();
		void setInputOverride(const spk::Keyboard *keyboard);
		void waitForInitialWorld();
		void placePlayer(const spk::Vector3 &position);
		[[nodiscard]] float cameraYawDegrees() const;
		[[nodiscard]] spk::Vector3 playerPosition() const;
		void setCaptureCamera(const spk::Vector3 &eye, const spk::Vector3 &target);
		void refreshScene();
#endif
	};
}
