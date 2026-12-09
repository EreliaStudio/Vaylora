#pragma once
#include "ui/widget/text_label.hpp"

class MainMenu final : public spk::TextLabel
{
public:
    explicit MainMenu(spk::Widget *parent) : spk::TextLabel("MainMenu", parent)
    {
        setText("Hello World");
        setTextSize({32});
        setAlignment({spk::Alignment::Horizontal::Center, spk::Alignment::Vertical::Center});
        activate();
    }
};
