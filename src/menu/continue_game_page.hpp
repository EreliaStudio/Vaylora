#pragma once

#include "menu/menu_page.hpp"
#include "save/save_repository.hpp"
#include "ui/text_model_view.hpp"
#include "ui/widget/push_button.hpp"
#include <functional>

namespace vlr
{
	class ContinueGamePage final : public MenuPage
	{
		const SaveRepository &_saves;
		SaveRepository::Catalog _catalog;
		spk::DataModel<std::string> _model;
		spk::TextLabel _title{"Title", this};
		spk::TextModelView _view{"Save list", &_model, this};
		spk::PushButton _load{"Load", this};
		spk::PushButton _back{"Back", this};
		spk::TextLabel _status{"Status", this};
		spk::PushButton::ClickContract _loadContract;
		spk::PushButton::ClickContract _backContract;

	public:
		ContinueGamePage(spk::Widget *parent, const SaveRepository &saves, std::function<void(std::filesystem::path)> start, std::function<void()> back);
		void refresh();
		void translate() override;
	};
}
