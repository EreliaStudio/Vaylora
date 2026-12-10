#include "debug/console_widget.hpp"

#ifdef VLR_ENABLE_MACROS
#	include "input/device_context.hpp"
#	include <sstream>
#	include <utility>

namespace vlr::debug
{
	ConsoleWidget::ConsoleWidget(spk::Widget *parent, std::function<void(std::string)> submit) :
		spk::Widget("Debug console", parent),
		_submit(std::move(submit))
	{
		using Policy = spk::Layout::SizePolicy;
		_background.setZOrder(-1);
		_background.activate();
		_history.activate();
		_history.contentObject().activate();
		_input.setPlaceholder("/macro --file=Path");
		_input.activate();
		_execute.setText(">");
		_execute.activate();
		_commandLayout.setElementPadding({6, 0});
		_commandLayout.addWidget(&_input, {Policy::Extend, Policy::Fixed});
		_commandLayout.addWidget(&_execute, {Policy::Fixed, Policy::Fixed});
		_layout.setElementPadding({0, 6});
		_layout.addWidget(&_history, {Policy::Extend, Policy::Extend});
		_layout.addLayout(&_commandLayout, {Policy::Extend, Policy::Fixed});
		_click = _execute.subscribeToClick([this] { _send(); });
		setTargetRenderPass(spk::Widget::PopupKey);
		setZOrder(100);
		append("Debug console - /help, /macro --file=Path, /stop");
		deactivate();
	}

	void ConsoleWidget::_onGeometryChange()
	{
		_background.setGeometry(geometry().atOrigin());
		_layout.setGeometry(geometry().atOrigin());
	}

	void ConsoleWidget::_send()
	{
		if (!_input.hasText())
		{
			return;
		}
		auto command = _input.textAsUTF8();
		_input.setText("");
		append("> " + command);
		_submit(std::move(command));
	}

	void ConsoleWidget::_updateState(spk::UpdateContext &, spk::DeviceContext &device)
	{
		const bool down = device.keyboard[spk::Keyboard::Return] == spk::InputState::Down;
		if (down && !_returnDown && _input.isFocused())
		{
			_send();
		}
		_returnDown = down;
	}

	void ConsoleWidget::append(const std::string &message)
	{
		constexpr std::size_t MaxHistoryLines = 200;
		std::istringstream input(message);
		for (std::string line; std::getline(input, line);)
		{
			_lines.push_back(std::move(line));
			if (_lines.size() > MaxHistoryLines)
			{
				_lines.pop_front();
			}
		}
		std::string text;
		for (const auto &line : _lines)
		{
			text += line + '\n';
		}
		_history.contentObject().setText(text);
	}
}
#endif
