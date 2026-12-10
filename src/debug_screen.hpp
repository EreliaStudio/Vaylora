#pragma once
#include "ui/layout/grid_layout.hpp"
#include "ui/widget/text_label.hpp"
#include <array>
#include <memory>
#include <stdexcept>
#include <string>

namespace vlr
{
	class DebugScreen : public spk::Widget
	{
		static constexpr unsigned Columns = 5, Rows = 20;
		struct Cell
		{
			std::unique_ptr<spk::TextLabel> label;
			std::string text;
		};
		std::array<Cell, Columns * Rows> _cells;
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
					auto &cell = _cells[column * Rows + row];
					cell.label = std::make_unique<spk::TextLabel>("Debug cell", this);
					cell.label->setTextSize({12});
					cell.label->setAlignment({spk::Alignment::Horizontal::Left, spk::Alignment::Vertical::Center});
					resetLabelSizeHint(*cell.label);
					_layout.setWidget(column, row, cell.label.get());
					cell.label->activate();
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
			auto &cell = _cells.at(column * Rows + row);
			if (cell.text == text)
			{
				return;
			}
			cell.text = std::move(text);
			cell.label->setText(std::string_view(cell.text));
			resetLabelSizeHint(*cell.label);
		}
	};
}
