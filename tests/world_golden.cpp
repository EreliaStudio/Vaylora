#include "sparkle_test.hpp"
#include "sparkle_test/gif_comparison.hpp"
#include "world_widget.hpp"
#include <filesystem>
#include <iostream>

int main(int argc, char** argv)
{
    if (argc != 3) return 2;
    try
    {
        const std::filesystem::path output = argv[1];
        const std::string scenario = argv[2];
        std::filesystem::create_directories(output);
        const auto bind=[](const char* name,spk::Keyboard::Key key){
            vlr::Services::ActionMapper.addControl(name,{{spk::ActionInput::Key{key,spk::InputState::Down}}});
        };
        bind("ToggleDebugScreen",spk::Keyboard::F7);
        bind("MoveForward",spk::Keyboard::Z);
        bind("MoveBack",spk::Keyboard::S);
        bind("MoveLeft",spk::Keyboard::Q);
        bind("MoveRight",spk::Keyboard::D);
        bind("Jump",spk::Keyboard::Space);
        vlr::Services::Translator.append("resources/i18n/en.json");
        auto& gl = sparkle_test::OpenGLTestContext::instance();
        gl.reset(vlr::Resolution);
        const std::string shape = scenario == "VoxelCube" ? "cube" : scenario == "VoxelSlope" ? "slope" : scenario == "VoxelSlab" ? "slab" : scenario == "VoxelStair" ? "stair" : "";
        vlr::WorldWidget world(nullptr, shape);
        auto& profiler = spk::Profiler::defaultProfiler();
        const auto render = [&] {
            gl.reset(vlr::Resolution);
            world.refreshScene();
            spk::RenderSnapshot::Builder builder;
            world.buildRenderSnapshot(builder);
            builder.build().execute(gl.renderContext());
            gl.requireNoErrors();
        };
        if (!shape.empty() || scenario == "RoomOverview" || scenario == "RoomTravelling")
        {
            std::vector<sparkle_test::FramebufferImage> frames;
            for (int i = 0; i < 72; ++i)
            {
                const float angle = 2.f * std::numbers::pi_v<float> * i / 72.f;
                if (!shape.empty())
                    world.setCaptureCamera({3.f*std::cos(angle), 1.6f, 3.f*std::sin(angle)}, {});
                else if (scenario == "RoomOverview")
                    world.setCaptureCamera({22.f*std::cos(angle), 17.f, 22.f*std::sin(angle)}, {});
                else
                {
                    const float t = i / 71.f;
                    world.setCaptureCamera({-8.f+16.f*t, 2.8f, 7.f-12.f*t}, {0,0.8f,-3});
                }
                render();
                frames.push_back(gl.capture());
            }
            sparkle_test::saveAnimationGif(frames, output / (scenario + ".gif"), 80);
            return 0;
        }
        if (scenario == "WorldOverview" || scenario == "VoxelShapes")
        {
            if (scenario == "VoxelShapes") world.placePlayer({-4,0.8f,2});
            render();
            const auto actual = output / (scenario + ".png");
            gl.save(actual);
            return 0;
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
                if (scenario == "ThirdPersonTraversal") { direction = i < 100 ? spk::Vector3{-1,0,0} : i < 220 ? spk::Vector3{0,0,-1} : spk::Vector3{0,0,1}; jump = i == 240; }
                else if (scenario == "CharacterMovement") direction = {1,0,0};
                else if (scenario == "CharacterCollision") direction = i < 180 ? spk::Vector3{0,0,-1} : spk::Vector3{1,0,0};
                else if (scenario == "CharacterStairs" || scenario == "CharacterSlope") direction = {0,0,i < 160 ? -1.f : 1.f};
                else if (scenario == "CharacterJump") jump = i == 30;
                else if (scenario == "CharacterRespawn" && i < 120) direction = {1,0,0};
            }
            world.advanceForTest(profiler, direction, jump);
            if (i % 6 == 0) { render(); frames.push_back(gl.capture()); }
        }
        const auto actual = output / (scenario + ".gif");
        sparkle_test::saveAnimationGif(frames, actual, 100);
        return 0;
    }
    catch (const std::exception& error)
    {
        std::cerr << error.what() << '\n';
        return 1;
    }
}
