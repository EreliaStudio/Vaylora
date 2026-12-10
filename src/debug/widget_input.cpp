#include "debug/widget_input.hpp"

#ifdef VLR_ENABLE_MACROS
#	include "core/event/record.hpp"
#	include "graphics/font.hpp"
#	include <stdexcept>
#	include <string>

namespace vlr::debug
{
	WidgetInput::WidgetInput(spk::Widget &root) :
		_root(root)
	{
	}

	spk::Widget &WidgetInput::_find(std::string_view path) const
	{
		auto *current = &_root;
		while (!path.empty())
		{
			const auto separator = path.find('/');
			const auto name = path.substr(0, separator);
			spk::Widget *next = nullptr;
			for (auto *child : current->children())
			{
				if (child != nullptr && child->isActive() && child->name() == name)
				{
					if (next != nullptr)
					{
						throw std::runtime_error("Ambiguous widget: " + std::string(name));
					}
					next = child;
				}
			}
			if (next == nullptr)
			{
				throw std::runtime_error("Active widget not found: " + std::string(name));
			}
			current = next;
			if (separator == std::string_view::npos)
			{
				return *current;
			}
			path.remove_prefix(separator + 1);
		}
		throw std::runtime_error("Empty widget path");
	}

	void WidgetInput::_click(const spk::Vector2Int &position, spk::Widget *expected)
	{
		if (!_root.viewRegion().scissor.contains(position))
		{
			throw std::runtime_error("Mouse position is outside the game viewport");
		}

		_mouse.deltaPosition = position - _mouse.position;
		_mouse.position = position;
		const spk::MouseMovedRecord moveRecord{{}, position};
		spk::MouseMovedEvent move(moveRecord, _mouse);
		_root.observePointer(move);
		_root.dispatch(move);

		_mouse[spk::Mouse::Left] = spk::InputState::Down;
		const spk::MouseButtonPressedRecord pressRecord{{}, spk::Mouse::Left};
		spk::MouseButtonPressedEvent press(pressRecord, _mouse);
		_root.observePointer(press);
		_root.dispatch(press);

		const auto &focus = press.focusChange(spk::FocusMode::Channel::Mouse);
		auto *receiver = focus && focus->type == spk::FocusMode::ChangeType::Take ? focus->widget : nullptr;
		bool matched = expected == nullptr;
		for (auto *widget = receiver; widget != nullptr; widget = widget->parent())
		{
			if (widget == expected)
			{
				matched = true;
				break;
			}
		}

		_mouse[spk::Mouse::Left] = spk::InputState::Up;
		const spk::MouseButtonReleasedRecord releaseRecord{{}, spk::Mouse::Left};
		spk::MouseButtonReleasedEvent release(releaseRecord, _mouse);
		if (receiver != nullptr)
		{
			receiver->dispatch(release);
		}
		else
		{
			_root.dispatch(release);
		}
		_mouse.deltaPosition = {};
		if (!matched)
		{
			throw std::runtime_error("The expected widget did not receive the mouse press");
		}
	}

	void WidgetInput::clickAt(const spk::Vector2Int &position)
	{
		_click(_root.viewRegion().viewport.anchor + position, nullptr);
	}

	void WidgetInput::clickWidget(std::string_view path)
	{
		auto &widget = _find(path);
		const auto &visible = widget.viewRegion().scissor;
		if (visible.width == 0 || visible.height == 0)
		{
			throw std::runtime_error("Widget is not visible: " + std::string(path));
		}
		_click(visible.anchor + spk::Vector2Int{static_cast<int>(visible.width / 2), static_cast<int>(visible.height / 2)}, &widget);
	}

	void WidgetInput::typeText(std::string_view text, const spk::Keyboard &keyboard)
	{
		for (const auto glyph : spk::Font::textFromUTF8(text))
		{
			const spk::TextInputRecord record{{}, glyph};
			spk::TextInputEvent event(record, keyboard);
			_root.dispatch(event);
			if (!event.consumed)
			{
				throw std::runtime_error("No focused widget accepted text input");
			}
		}
	}
}
#endif
