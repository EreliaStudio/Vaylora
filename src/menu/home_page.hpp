#pragma once

#include "menu/menu_page.hpp"
#include "ui/widget/push_button.hpp"
#include <functional>

namespace vlr
{
	class HomePage final : public MenuPage
	{
		spk::TextLabel _title{"Title", this};
		spk::PushButton _newGame{"New game", this};
		spk::PushButton _continue{"Continue", this};
		spk::PushButton _settings{"Settings", this};
		spk::PushButton _quit{"Quit", this};
		spk::TextLabel _status{"Status", this};
		spk::PushButton::ClickContract _newGameContract;
		spk::PushButton::ClickContract _continueContract;
		spk::PushButton::ClickContract _settingsContract;
		spk::PushButton::ClickContract _quitContract;

	public:
		HomePage(spk::Widget *parent, std::function<void()> newGame, std::function<void()> continueGame, std::function<void()> settings, std::function<void()> quit);
		void translate() override;
		void showLoadError();
	};
}
