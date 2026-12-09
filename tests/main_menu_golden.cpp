#include "sparkle_test.hpp"
#include "main_menu.hpp"
#include <filesystem>
#include <iostream>
#include <exception>

int main(int argc, char **argv)
{
    if (argc != 3) return 2;
    const std::filesystem::path output = argv[1], reference = argv[2];
    try
    {
        std::filesystem::create_directories(output);
        std::cerr << "Initializing OpenGL context\n";
        auto &context = sparkle_test::OpenGLTestContext::instance();
        context.reset({960, 540});
        std::cerr << "Constructing menu\n";
        MainMenu menu(nullptr);
        menu.setGeometry({.anchor = {0, 0}, .size = {960, 540}});
        spk::RenderSnapshot::Builder builder;
        menu.buildRenderSnapshot(builder);
        std::cerr << "Executing render snapshot\n";
        builder.build().execute(context.renderContext());
        context.requireNoErrors();
        const auto actual = output / "main_menu.png";
        context.save(actual);
        std::cerr << "Captured: " << actual << "\n";
        if (!std::filesystem::exists(reference))
        {
            std::cerr << "Golden reference missing; review the captured PNG first.\n";
            return 1;
        }
        std::filesystem::copy_file(reference, output / "main_menu_expected.png",
            std::filesystem::copy_options::overwrite_existing);
        return sparkle_test::compareImages(actual, reference, output / "main_menu_diff.png").matches ? 0 : 1;
    }
    catch (const std::exception& error)
    {
        std::cerr << "Golden test failed: " << error.what() << '\n';
        return 1;
    }
}
