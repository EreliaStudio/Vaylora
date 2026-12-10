#pragma once

#include "menu/menu_page.hpp"
#include "save/save_repository.hpp"
#include "ui/widget/check_box.hpp"
#include "ui/widget/numeric_spin_box.hpp"
#include "ui/widget/push_button.hpp"
#include "ui/widget/text_edit.hpp"
#include <functional>

namespace vlr
{
	class NewGamePage final : public MenuPage
	{
		const SaveRepository &_saves;
		WorldConfiguration _defaults;
		spk::TextLabel _title{"Title", this};
		spk::TextEdit _name{"name", this};
		spk::TextLabel _widthLabel{"Width label", this};
		spk::UnsignedIntSpinBox _width{"Width", this};
		spk::TextLabel _depthLabel{"Depth label", this};
		spk::UnsignedIntSpinBox _depth{"Depth", this};
		spk::CheckBox _showcase{"Traversal showcase", this};
		spk::PushButton _create{"create", this};
		spk::PushButton _back{"Back", this};
		spk::TextLabel _status{"Status", this};
		spk::PushButton::ClickContract _createContract;
		spk::PushButton::ClickContract _backContract;

	public:
		NewGamePage(spk::Widget *parent, const SaveRepository &saves, WorldConfiguration defaults, std::function<void(std::filesystem::path)> start, std::function<void()> back);
		void translate() override;
	};
}
