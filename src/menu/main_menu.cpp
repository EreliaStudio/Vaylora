#include "menu/main_menu.hpp"
#include <utility>

namespace vlr
{
	MainMenu::MainMenu(spk::Widget *parent, Configuration &configuration, const std::filesystem::path &configurationPath,
		std::function<void(std::filesystem::path)> start, std::function<void()> quit, const std::filesystem::path &saveDirectory) :
		spk::Widget("main-menu", parent),
		_saves(saveDirectory),
		_backgroundImage(spk::Image::open("resources/texture/main_menu.png")),
		_home(this, [this] { _show(_newGame); }, [this] { _continue.refresh(); _show(_continue); }, [this] { _settings.refresh(); _show(_settings); }, std::move(quit)),
		_newGame(this, _saves, WorldConfiguration::load(configuration.world), start, [this] { _show(_home); }),
		_continue(this, _saves, std::move(start), [this] { _show(_home); }),
		_settings(this, configuration, configurationPath, [this] { _translate(); }, [this] { _show(_home); })
	{
		_background.setZOrder(-1);
		_background.activate();
		_show(_home);
		activate();
	}

	void MainMenu::_show(MenuPage &page)
	{
		_home.deactivate();
		_newGame.deactivate();
		_continue.deactivate();
		_settings.deactivate();
		_current = &page;
		_current->setGeometry(geometry().atOrigin());
		_current->activate();
	}

	void MainMenu::_translate()
	{
		_home.translate();
		_newGame.translate();
		_continue.translate();
		_settings.translate();
	}

	void MainMenu::_onGeometryChange()
	{
		_background.setGeometry(geometry().atOrigin());
		if (_current != nullptr)
		{
			_current->setGeometry(geometry().atOrigin());
		}
	}

	void MainMenu::showLoadError()
	{
		_show(_home);
		_home.showLoadError();
	}
}
