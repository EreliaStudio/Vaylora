#include "menu/menu_page.hpp"
#include <algorithm>

namespace vlr
{
	MenuPage::MenuPage(const std::string &name, spk::Widget *parent, spk::Vector2UInt preferredArea) :
		spk::Widget(name, parent),
		_preferredArea(preferredArea)
	{
		_layout.setElementPadding({0, 8});
	}

	void MenuPage::_addWidget(spk::Widget &widget, bool stretch)
	{
		using Policy = spk::Layout::SizePolicy;
		_layout.addWidget(&widget, {Policy::Extend, stretch ? Policy::Extend : Policy::Fixed});
		widget.activate();
	}

	void MenuPage::_onGeometryChange()
	{
		const auto width = std::min(geometry().width, _preferredArea.x);
		const auto height = std::min(geometry().height, _preferredArea.y);
		_layout.setGeometry({.anchor = {static_cast<int>((geometry().width - width) / 2), static_cast<int>((geometry().height - height) / 2)}, .size = {width, height}});
	}
}
