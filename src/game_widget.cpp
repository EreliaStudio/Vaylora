#include "game_widget.hpp"
#include <exception>
#include <utility>

namespace vlr
{
	GameWidget::GameWidget(spk::Widget *parent, Configuration &configuration, const std::filesystem::path &configurationPath, std::function<void()> quit) :
		spk::Widget("Game", parent),
		_menu(this, configuration, configurationPath, [this](std::filesystem::path path) { _pendingWorld = std::move(path); }, std::move(quit))
	{
		setGeometry(parent->geometry().atOrigin());
		activate();
	}

	void GameWidget::_onGeometryChange()
	{
		_menu.setGeometry(geometry().atOrigin());
		if (_world)
		{
			_world->setGeometry(geometry().atOrigin());
		}
	}

	void GameWidget::_updateState(spk::UpdateContext &)
	{
		if (!_pendingWorld)
		{
			return;
		}
		const auto path = std::exchange(_pendingWorld, std::nullopt);
		try
		{
			_world = std::make_unique<WorldWidget>(this, *path);
			_world->setGeometry(geometry().atOrigin());
			_menu.deactivate();
		} catch (const std::exception &)
		{
			_world.reset();
			_menu.showLoadError();
		}
	}
}
