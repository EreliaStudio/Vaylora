#pragma once
#include "ui/layout/grid_layout.hpp"
#include "ui/widget/text_label.hpp"
#include <array>
#include <memory>
#include <stdexcept>
#include <string>
#include <utility>

namespace vlr
{
	class DebugScreen : public spk::Widget
	{
		static constexpr unsigned Columns = 5;
		static constexpr unsigned Rows = 20;
		std::array<std::unique_ptr<spk::TextLabel>, Columns * Rows> _labels;
		spk::GridLayoutFixedGrid<Columns, Rows> _layout;

		static void resetLabelSizeHint(spk::TextLabel &label)
		{
			// Debug columns must stay stable even when the displayed values change.
			label.setMinimalSize({0, 0});
			label.setPreferredSize({0, 0});
		}

	protected:
		void _onGeometryChange() override
		{
			_layout.setGeometry(geometry().atOrigin());
		}

	public:
		explicit DebugScreen(spk::Widget *parent) :
			Widget("Debug screen", parent)
		{
			setTargetRenderPass(spk::Widget::PopupKey);
			for (unsigned column = 0; column < Columns; ++column)
			{
				for (unsigned row = 0; row < Rows; ++row)
				{
					auto &label = _labels[column * Rows + row];
					label = std::make_unique<spk::TextLabel>("Debug cell", this);
					label->setTextSize({12});
					label->setAlignment({spk::Alignment::Horizontal::Left, spk::Alignment::Vertical::Center});
					resetLabelSizeHint(*label);
					_layout.setWidget(column, row, label.get());
					label->activate();
				}
			}
			deactivate();
		}
		void setEntry(unsigned column, unsigned row, std::string text)
		{
			if (column >= Columns || row >= Rows)
			{
				throw std::out_of_range("Debug screen cell out of range");
			}
			auto &label = _labels.at(column * Rows + row);
			auto value = spk::Font::textFromUTF8(text);
			if (label->text() == value)
			{
				return;
			}
			label->setText(std::move(value));
			resetLabelSizeHint(*label);
		}
	};
}
