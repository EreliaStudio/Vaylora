#pragma once
#include <array>
#include <memory>
#include <string>
#include "ui/widget/text_label.hpp"
namespace vaylora {
class DebugScreen : public spk::Widget {
    static constexpr unsigned Columns = 5, Rows = 20;
    struct Cell { std::unique_ptr<spk::TextLabel> label; std::string text; };
    std::array<Cell, Columns * Rows> _cells;
protected:
    void _onGeometryChange() override {
        const auto size = geometry().size;
        for (unsigned c=0; c<Columns; ++c)
            for (unsigned r=0; r<Rows; ++r) {
                auto& cell = _cells[c*Rows+r];
                if (cell.label) cell.label->setGeometry({
                    .anchor={static_cast<int>(c*size.x/Columns),static_cast<int>(r*size.y/Rows)},
                    .size={(c+1)*size.x/Columns-c*size.x/Columns,(r+1)*size.y/Rows-r*size.y/Rows}});
            }
    }
public:
    explicit DebugScreen(spk::Widget* parent) : Widget("Debug screen",parent) {
        setTargetRenderPass(spk::Widget::PopupKey);
        for (auto& cell : _cells) {
            cell.label = std::make_unique<spk::TextLabel>("Debug cell",this);
            cell.label->setTextSize({12});
            cell.label->setAlignment({spk::Alignment::Horizontal::Left,spk::Alignment::Vertical::Center});
            cell.label->activate();
        }
        deactivate();
    }
    void setEntry(unsigned column,unsigned row,std::string text) {
        auto& cell = _cells.at(column*Rows+row);
        if (cell.text == text) return;
        cell.text = std::move(text);
        cell.label->setText(std::string_view(cell.text));
    }
};
}
