#pragma once

#include "menu/main_menu.hpp"
#include "world_widget.hpp"
#include <memory>
#include <optional>

namespace vlr
{
	class GameWidget final : public spk::Widget
	{
		std::optional<std::filesystem::path> _pendingWorld;
		MainMenu _menu;
		std::unique_ptr<WorldWidget> _world;

	protected:
		void _onGeometryChange() override;
		void _updateState(spk::UpdateContext &context) override;

	public:
		GameWidget(spk::Widget *parent, Configuration &configuration, const std::filesystem::path &configurationPath, std::function<void()> quit);
	};
}
