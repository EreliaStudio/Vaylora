#pragma once

#include "graphics/image.hpp"
#include "menu/continue_game_page.hpp"
#include "menu/home_page.hpp"
#include "menu/new_game_page.hpp"
#include "menu/settings_page.hpp"
#include "ui/widget/image_label.hpp"

namespace vlr
{
	class MainMenu final : public spk::Widget
	{
		SaveRepository _saves;
		spk::Image _backgroundImage;
		spk::ImageLabel _background{"Background", &_backgroundImage, this};
		HomePage _home;
		NewGamePage _newGame;
		ContinueGamePage _continue;
		SettingsPage _settings;
		MenuPage *_current = nullptr;

		void _show(MenuPage &page);
		void _translate();

	protected:
		void _onGeometryChange() override;

	public:
		MainMenu(spk::Widget *parent, Configuration &configuration, const std::filesystem::path &configurationPath,
			std::function<void(std::filesystem::path)> start, std::function<void()> quit, const std::filesystem::path &saveDirectory);
		void showLoadError();
	};
}
