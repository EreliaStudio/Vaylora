#include "menu/new_game_page.hpp"
#include "services/translator.hpp"
#include "services/macro_event_service.hpp"
#include <array>
#include <exception>
#include <utility>

namespace vlr
{
	NewGamePage::NewGamePage(spk::Widget *parent, const SaveRepository &saves, WorldConfiguration defaults, std::function<void(std::filesystem::path)> start, std::function<void()> back) :
		MenuPage("new-game", parent, {420, 470}),
		_saves(saves),
		_defaults(std::move(defaults))
	{
		_width.setValue(_defaults.size.x);
		_depth.setValue(_defaults.size.y);
		_width.setStep(16);
		_depth.setStep(16);
		_showcase.setChecked(_defaults.flatShowcase);
		for (spk::Widget *widget : std::array<spk::Widget *, 10>{&_title, &_name, &_widthLabel, &_width, &_depthLabel, &_depth, &_showcase, &_create, &_back, &_status})
		{
			_addWidget(*widget);
		}
		_createContract = _create.subscribeToClick([this, start = std::move(start)] {
			try
			{
				WorldConfiguration world = _defaults;
				world.size = {_width.value(), _depth.value()};
				world.flatShowcase = _showcase.isChecked();
				if (_width.valueEdit().validationState() == spk::TextEdit::ValidationState::Invalid ||
					_depth.valueEdit().validationState() == spk::TextEdit::ValidationState::Invalid)
				{
					_status.setText(Services::Translator.translate("menu.invalid_configuration"));
					VLR_MACRO_EVENT("world.load-failed");
					return;
				}
				start(_saves.create(_name.textAsUTF8(), world));
				_status.setText("");
			} catch (const std::exception &)
			{
				_status.setText(Services::Translator.translate("menu.create_failed"));
				VLR_MACRO_EVENT("world.load-failed");
			}
		});
		_backContract = _back.subscribeToClick(std::move(back));
		translate();
	}

	void NewGamePage::translate()
	{
		_title.setText(Services::Translator.translate("menu.new_game"));
		_name.setPlaceholder(Services::Translator.translate("menu.save_name"));
		_widthLabel.setText(Services::Translator.translate("menu.world_width"));
		_depthLabel.setText(Services::Translator.translate("menu.world_depth"));
		_showcase.setText(Services::Translator.translate("menu.showcase"));
		_create.setText(Services::Translator.translate("menu.create"));
		_back.setText(Services::Translator.translate("menu.back"));
		_status.setText("");
	}
}
