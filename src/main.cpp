#include "core/application.hpp"
#include "ui/widget/text_label.hpp"

int main()
{
    spk::Application application;

    spk::Window::Configuration configuration{
        .title = "Vaylora",
        .area = {.anchor = {100, 100}, .size = {960, 540}}
    };
    spk::Window &window = application.createWindow("Vaylora", configuration);

    spk::TextLabel helloWorld("Hello World", &window.root());
    helloWorld.setText("Hello World");
    helloWorld.setTextSize({32});
    helloWorld.setAlignment({
        spk::Alignment::Horizontal::Center,
        spk::Alignment::Vertical::Center
    });
    helloWorld.activate();

    return application.run();
}
