#pragma once

#include "menu/main_menu.hpp"
#include "world_widget.hpp"
#ifdef VLR_ENABLE_MACROS
#	include "debug/console_widget.hpp"
#	include "debug/macro_runtime.hpp"
#	include "debug/widget_input.hpp"
#endif
#include <memory>
#include <optional>

namespace vlr
{
	class GameWidget final : public spk::Widget
	{
		std::optional<std::filesystem::path> _pendingWorld;
		MainMenu _menu;
		std::unique_ptr<WorldWidget> _world;
#ifdef VLR_ENABLE_MACROS
		debug::ConsoleWidget _console;
		debug::MacroRuntime _macro;
		debug::WidgetInput _widgetInput{*this};
		debug::MacroRuntime::Duration _previousDelta{};
		spk::Keyboard _neutralKeyboard;
		bool _consoleKeyDown = false;
		bool _injectingClick = false;
		std::function<void(const std::string &, bool)> _snapshot;
		std::function<void(const std::string &, int, bool)> _gifshot;

		void _registerCommands();
		WorldWidget &_requireWorld();
#endif
		void _loadPendingWorld();

	protected:
		void _onGeometryChange() override;
		void _updateState(spk::UpdateContext &context) override;
#ifdef VLR_ENABLE_MACROS
		void _updateState(spk::UpdateContext &context, spk::DeviceContext &device) override;
#endif

	public:
		GameWidget(spk::Widget *parent, Configuration &configuration, const std::filesystem::path &configurationPath, std::function<void()> quit, const std::filesystem::path &saveDirectory = "saves");
#ifdef VLR_ENABLE_MACROS
		debug::MacroRuntime &macro() noexcept;
		WorldWidget *world() noexcept;
		void setCaptureHandlers(std::function<void(const std::string &, bool)> snapshot, std::function<void(const std::string &, int, bool)> gifshot);
#endif
	};
}
