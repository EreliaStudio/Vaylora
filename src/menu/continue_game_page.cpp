#include "menu/continue_game_page.hpp"
#include "services/translator.hpp"
#include <exception>
#include <utility>

namespace vlr
{
	ContinueGamePage::ContinueGamePage(spk::Widget *parent, const SaveRepository &saves, std::function<void(std::filesystem::path)> start, std::function<void()> back) :
		MenuPage("Continue game", parent, {440, 400}),
		_saves(saves)
	{
		_addWidget(_title);
		_addWidget(_view, true);
		_addWidget(_status);
		_addWidget(_load);
		_addWidget(_back);
		_view.defaultDelegate().setRowHeight(36);
		_loadContract = _load.subscribeToClick([this, start = std::move(start)] {
			if (const auto row = _view.selectedRow(); row && *row < _catalog.entries.size())
			{
				start(_catalog.entries[*row].path);
			}
			else
			{
				_status.setText(Services::Translator.translate("menu.select_save"));
			}
		});
		_backContract = _back.subscribeToClick(std::move(back));
		translate();
	}

	void ContinueGamePage::refresh()
	{
		_model.clear();
		_catalog = {};
		try
		{
			_catalog = _saves.list();
			for (const auto &entry : _catalog.entries)
			{
				_model.append(entry.name);
			}
			if (!_catalog.entries.empty())
			{
				_view.setSelectedRow(0);
			}
			if (_catalog.invalidCount != 0)
			{
				_status.setText(Services::Translator.translate("menu.invalid_saves", _catalog.invalidCount));
			}
			else
			{
				_status.setText(_catalog.entries.empty() ? Services::Translator.translate("menu.no_saves") : "");
			}
		} catch (const std::exception &)
		{
			_status.setText(Services::Translator.translate("menu.list_failed"));
		}
	}

	void ContinueGamePage::translate()
	{
		_title.setText(Services::Translator.translate("menu.continue"));
		_load.setText(Services::Translator.translate("menu.load"));
		_back.setText(Services::Translator.translate("menu.back"));
	}
}
