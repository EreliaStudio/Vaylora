#include "menu/home_page.hpp"
#include "services/translator.hpp"
#include <utility>

namespace vlr
{
	HomePage::HomePage(spk::Widget *parent, std::function<void()> newGame, std::function<void()> continueGame, std::function<void()> settings, std::function<void()> quit) :
		MenuPage("Home", parent, {300, 340})
	{
		_title.setText("Vaylora");
		_title.setTextSize({32});
		_addWidget(_title);
		_addWidget(_newGame, true);
		_addWidget(_continue, true);
		_addWidget(_settings, true);
		_addWidget(_quit, true);
		_addWidget(_status);
		_newGameContract = _newGame.subscribeToClick(std::move(newGame));
		_continueContract = _continue.subscribeToClick(std::move(continueGame));
		_settingsContract = _settings.subscribeToClick(std::move(settings));
		_quitContract = _quit.subscribeToClick(std::move(quit));
		translate();
	}

	void HomePage::translate()
	{
		_newGame.setText(Services::Translator.translate("menu.new_game"));
		_continue.setText(Services::Translator.translate("menu.continue"));
		_settings.setText(Services::Translator.translate("menu.settings"));
		_quit.setText(Services::Translator.translate("menu.quit"));
		_status.setText("");
	}

	void HomePage::showLoadError()
	{
		_status.setText(Services::Translator.translate("menu.load_failed"));
	}
}
