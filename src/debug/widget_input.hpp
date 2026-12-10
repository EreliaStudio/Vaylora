#pragma once

#ifdef VLR_ENABLE_MACROS
#	include "input/keyboard.hpp"
#	include "input/mouse.hpp"
#	include "ui/widget.hpp"
#	include <string_view>

namespace vlr::debug
{
	class WidgetInput
	{
		spk::Widget &_root;
		spk::Mouse _mouse;

		[[nodiscard]] spk::Widget &_find(std::string_view path) const;
		void _click(const spk::Vector2Int &position, spk::Widget *expected);

	public:
		explicit WidgetInput(spk::Widget &root);
		void clickAt(const spk::Vector2Int &position);
		void clickWidget(std::string_view path);
		void typeText(std::string_view text, const spk::Keyboard &keyboard);
	};
}
#endif
