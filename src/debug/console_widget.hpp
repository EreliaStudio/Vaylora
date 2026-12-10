#pragma once

#ifdef VLR_ENABLE_MACROS
#	include <ostream>
#	include <string_view>
#	include "ui/layout/linear_layout.hpp"
#	include "ui/widget/panel.hpp"
#	include "ui/widget/push_button.hpp"
#	include "ui/widget/scroll_area.hpp"
#	include "ui/widget/text_area.hpp"
#	include "ui/widget/text_edit.hpp"
#	include <deque>
#	include <functional>

namespace vlr::debug
{
	class ConsoleWidget final : public spk::Widget
	{
		spk::Panel _background{"Console background", this};
		spk::ScrollArea<spk::TextArea> _history{"History", this};
		spk::TextEdit _input{"Command", this};
		spk::PushButton _execute{"Execute", this};
		spk::HorizontalLayout _commandLayout;
		spk::VerticalLayout _layout;
		std::deque<std::string> _lines;
		std::function<void(std::string)> _submit;
		spk::PushButton::ClickContract _click;
		bool _returnDown = false;

		void _send();

	protected:
		void _onGeometryChange() override;
		void _updateState(spk::UpdateContext &, spk::DeviceContext &device) override;

	public:
		ConsoleWidget(spk::Widget *parent, std::function<void(std::string)> submit);
		void append(const std::string &message);
	};
}
#endif
