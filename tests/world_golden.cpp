#include "sparkle_test.hpp"
#include "sparkle_test/gif_comparison.hpp"
#include "world_widget.hpp"
#include <filesystem>
#include <iostream>

int main(int argc, char** argv)
{
    if (argc != 4) return 2;
    try
    {
        const std::filesystem::path output = argv[1], references = argv[2];
        const std::string scenario = argv[3];
        std::filesystem::create_directories(output);
        vlr::Services::Translator.append("resources/i18n/en.json");
        auto& gl = sparkle_test::OpenGLTestContext::instance();
        gl.reset(vlr::Resolution);
        vlr::WorldWidget world(nullptr);
        auto& profiler = spk::Profiler::defaultProfiler();
        const auto render = [&] {
            gl.reset(vlr::Resolution);
            world.refreshScene();
            spk::RenderSnapshot::Builder builder;
            world.buildRenderSnapshot(builder);
            builder.build().execute(gl.renderContext());
            gl.requireNoErrors();
        };
        if (scenario == "WorldOverview" || scenario == "VoxelShapes")
        {
            if (scenario == "VoxelShapes") world.placePlayer({-4,0.8f,2});
            render();
            const auto actual = output / (scenario + ".png");
            const auto expected = references / (scenario + ".png");
            gl.save(actual);
            if (!std::filesystem::exists(expected)) return 1;
            std::filesystem::copy_file(expected, output / (scenario + "_expected.png"), std::filesystem::copy_options::overwrite_existing);
            return sparkle_test::compareImages(actual, expected, output / (scenario + "_diff.png")).matches ? 0 : 1;
        }
        if (scenario == "CharacterStairs") world.placePlayer({-6,0.8f,2});
        if (scenario == "CharacterSlope") world.placePlayer({6,0.8f,0});
        if (scenario == "CharacterRespawn") world.placePlayer({8,0.8f,6});
        std::vector<sparkle_test::FramebufferImage> frames;
        for (int i = 0; i < 300; ++i)
        {
            spk::Vector3 direction{};
            bool jump = false;
            if (i >= 20)
            {
                if (scenario == "CharacterMovement") direction = {1,0,0};
                else if (scenario == "CharacterCollision") direction = i < 180 ? spk::Vector3{0,0,-1} : spk::Vector3{1,0,0};
                else if (scenario == "CharacterStairs" || scenario == "CharacterSlope") direction = {0,0,i < 160 ? -1.f : 1.f};
                else if (scenario == "CharacterJump") jump = i == 30;
                else if (scenario == "CharacterRespawn" && i < 120) direction = {1,0,0};
            }
            world.advanceForTest(profiler, direction, jump);
            if (i % 6 == 0) { render(); frames.push_back(gl.capture()); }
        }
        const auto actual = output / (scenario + ".gif");
        const auto expected = references / (scenario + ".gif");
        sparkle_test::saveAnimationGif(frames, actual, 100);
        if (!std::filesystem::exists(expected)) return 1;
        std::filesystem::copy_file(expected, output / (scenario + "_expected.gif"), std::filesystem::copy_options::overwrite_existing);
        return sparkle_test::compareAnimationGif(frames, expected, actual, output / scenario).matches ? 0 : 1;
    }
    catch (const std::exception& error)
    {
        std::cerr << error.what() << '\n';
        return 1;
    }
}
