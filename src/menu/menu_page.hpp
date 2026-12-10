#pragma once

#include <ostream>
#include <string_view>
#include "ui/layout/linear_layout.hpp"
#include "ui/widget.hpp"

namespace vlr
{
	class MenuPage : public spk::Widget
	{
		spk::VerticalLayout _layout;
		spk::Vector2UInt _preferredArea;

	protected:
		void _onGeometryChange() override;
		void _addWidget(spk::Widget &widget, bool stretch = false);

	public:
		MenuPage(const std::string &name, spk::Widget *parent, spk::Vector2UInt preferredArea);
		virtual void translate() = 0;
	};
}
