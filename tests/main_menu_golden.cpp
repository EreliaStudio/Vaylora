#include "sparkle_test.hpp"
#include "main_menu.hpp"
#include <filesystem>
#include <iostream>

int main(int argc, char **argv)
{
    if (argc != 3) return 2;
    const std::filesystem::path output = argv[1], reference = argv[2];
    std::filesystem::create_directories(output);
    auto &context = sparkle_test::OpenGLTestContext::instance();
    context.reset({960, 540});
    MainMenu menu(nullptr);
    menu.setGeometry({.anchor = {0, 0}, .size = {960, 540}});
    spk::RenderSnapshot::Builder builder;
    menu.buildRenderSnapshot(builder);
    builder.build().execute(context.renderContext());
    context.requireNoErrors();
    const auto actual = output / "main_menu.png";
    context.save(actual);
    if (!std::filesystem::exists(reference))
    {
        std::cerr << "Golden reference missing; review the captured PNG first.\n";
        return 1;
    }
    return sparkle_test::compareImages(actual, reference, output / "main_menu_diff.png").matches ? 0 : 1;
}
