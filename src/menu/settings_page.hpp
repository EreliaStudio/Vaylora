#pragma once

#include "configuration.hpp"
#include "menu/menu_page.hpp"
#include "ui/widget/combo_box.hpp"
#include "ui/widget/push_button.hpp"
#include <functional>

namespace vlr
{
	class SettingsPage final : public MenuPage
	{
		Configuration &_configuration;
		std::filesystem::path _configurationPath;
		spk::DataModel<std::string> _languages{"English", "Français"};
		spk::TextLabel _title{"Title", this};
		spk::TextLabel _languageLabel{"Language label", this};
		spk::ComboBox _language{"Language", this};
		spk::PushButton _apply{"Apply", this};
		spk::PushButton _back{"Back", this};
		spk::TextLabel _status{"Status", this};
		spk::PushButton::ClickContract _applyContract;
		spk::PushButton::ClickContract _backContract;

	public:
		SettingsPage(spk::Widget *parent, Configuration &configuration, std::filesystem::path configurationPath, std::function<void()> changed, std::function<void()> back);
		void refresh();
		void translate() override;
	};
}
