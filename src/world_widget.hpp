#pragma once
#include "shortcut_center.hpp"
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

	protected:
		void _onGeometryChange() override;
		void _updateState(spk::UpdateContext &context, spk::DeviceContext &device) override;

	public:
		explicit WorldWidget(spk::Widget *parent, const std::filesystem::path &worldConfig = "resources/config/world.json");
#ifdef VLR_ENABLE_MACROS
		void waitForInitialWorld();
		void placePlayer(const spk::Vector3 &position);
		[[nodiscard]] float cameraYawDegrees() const;
		[[nodiscard]] spk::Vector3 playerPosition() const;
		void setCaptureCamera(const spk::Vector3 &eye, const spk::Vector3 &target);
		void refreshScene();
#endif
	};
}
