#include "menu/settings_page.hpp"
#include "services/translator.hpp"
#include <exception>
#include <utility>

namespace vlr
{
	SettingsPage::SettingsPage(spk::Widget *parent, Configuration &configuration, std::filesystem::path configurationPath, std::function<void()> changed, std::function<void()> back) :
		MenuPage("Settings", parent, {360, 280}),
		_configuration(configuration),
		_configurationPath(std::move(configurationPath))
	{
		_addWidget(_title);
		_addWidget(_languageLabel);
		_addWidget(_language);
		_addWidget(_apply);
		_addWidget(_back);
		_addWidget(_status);
		_language.setModel(&_languages);
		_applyContract = _apply.subscribeToClick([this, changed = std::move(changed)] {
			const auto row = _language.selectedRow();
			if (!row)
			{
				return;
			}
			auto candidate = _configuration;
			candidate.i18n = *row == 0 ? "resources/i18n/en.json" : "resources/i18n/fr.json";
			try
			{
				Services::Translator.load(candidate.i18n);
				candidate.save(_configurationPath);
				_configuration = std::move(candidate);
				changed();
				_status.setText(Services::Translator.translate("menu.settings_saved"));
			} catch (const std::exception &)
			{
				Services::Translator.load(_configuration.i18n);
				_status.setText(Services::Translator.translate("menu.settings_failed"));
			}
		});
		_backContract = _back.subscribeToClick(std::move(back));
		translate();
	}

	void SettingsPage::refresh()
	{
		_language.setSelectedRow(_configuration.i18n.filename() == "fr.json" ? 1 : 0);
		_status.setText("");
	}

	void SettingsPage::translate()
	{
		_title.setText(Services::Translator.translate("menu.settings"));
		_languageLabel.setText(Services::Translator.translate("menu.language"));
		_apply.setText(Services::Translator.translate("menu.apply"));
		_back.setText(Services::Translator.translate("menu.back"));
	}
}
