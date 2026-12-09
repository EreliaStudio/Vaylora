#include "core/application.hpp"
#include "main_menu.hpp"

int main()
{
    spk::Application application;

    spk::Window::Configuration configuration{
        .title = "Vaylora",
        .area = {.anchor = {100, 100}, .size = {960, 540}}
    };
    spk::Window &window = application.createWindow("Vaylora", configuration);

    MainMenu menu(&window.root());
    menu.setGeometry({.anchor = {0, 0}, .size = {960, 540}});

    return application.run();
}
