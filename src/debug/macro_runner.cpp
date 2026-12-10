#ifdef VLR_ENABLE_MACROS
#include "sparkle_test.hpp"
#include "sparkle_test/gif_comparison.hpp"
#include "world_widget.hpp"
#include <algorithm>
#include <cmath>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <numbers>
#include <sstream>
#include <stdexcept>
#include <string>
#include <vector>

// Macro time is simulated time. Every step advances the engine by one fixed tick.
namespace vlr::debug {
int runMacro(const std::filesystem::path& macroFile,const std::filesystem::path& output,const std::filesystem::path& worldConfig)
{
    try {
        std::filesystem::create_directories(output);
        auto& gl=sparkle_test::OpenGLTestContext::instance();
        gl.reset(vlr::Resolution);

        std::ifstream input(macroFile);
        if (!input) throw std::runtime_error("Cannot open macro: "+macroFile.string());
        std::vector<std::string> lines;
        for(std::string line;std::getline(input,line);) lines.push_back(line);
        std::string shape;
        for(const auto& line:lines) {
            std::istringstream parser(line);
            std::string command;
            parser>>command;
            if(command=="shape") {parser>>shape;break;}
        }
        vlr::WorldWidget world(nullptr,shape,worldConfig);
        auto& profiler=spk::Profiler::defaultProfiler();
        const auto render=[&] {
            gl.reset(vlr::Resolution);
            world.refreshScene();
            spk::RenderSnapshot::Builder builder;
            world.buildRenderSnapshot(builder);
            builder.build().execute(gl.renderContext());
            gl.requireNoErrors();
        };
        struct Recording {
            std::filesystem::path path;
            int remaining=0;
            std::vector<sparkle_test::FramebufferImage> frames;
        };
        std::vector<Recording> recordings;
        spk::Vector3 held{};
        bool orbit=false;
        float orbitRadius=3.f,orbitHeight=1.6f,orbitAngle=0.f;
        constexpr int tickMs=16;
        const auto frame=[&] {
            if(orbit) {
                world.setCaptureCamera({orbitRadius*std::cos(orbitAngle),orbitHeight,orbitRadius*std::sin(orbitAngle)},{});
                orbitAngle+=2.f*std::numbers::pi_v<float>/72.f;
            }
            render();
        };
        const auto advance=[&](int milliseconds) {
            if(milliseconds<0) throw std::runtime_error("Negative wait duration");
            for(int t=0;t<milliseconds;t+=tickMs) {
                world.advanceForTest(profiler,held);
                for(auto& recording:recordings) if(recording.remaining>0) {
                    frame();
                    recording.frames.push_back(gl.capture());
                    recording.remaining-=tickMs;
                }
            }
        };
        for(std::size_t i=0;i<lines.size();++i) {
            std::istringstream parser(lines[i]);
            std::string command;
            parser>>command;
            if(command.empty() || command[0]=='#' || command=="shape") continue;
            if(command=="wait") {
                int ms; if(!(parser>>ms)) throw std::runtime_error("wait requires milliseconds");
                advance(ms);
            } else if(command=="move" || command=="keydown" || command=="keypress") {
                std::string direction;
                if(!(parser>>direction)) throw std::runtime_error("move requires direction");
                if(direction=="Z" || direction=="north") held={0,0,-1};
                else if(direction=="S" || direction=="south") held={0,0,1};
                else if(direction=="Q" || direction=="west") held={-1,0,0};
                else if(direction=="D" || direction=="east") held={1,0,0};
                else throw std::runtime_error("Unsupported direction: "+direction);
            } else if(command=="keyup" || command=="key up") {
                held={};
            } else if(command=="command") {
                std::string subcommand; parser>>subcommand;
                if(subcommand!="teleport") throw std::runtime_error("Unsupported command: "+subcommand);
                float x,y,z;
                if(!(parser>>x>>y>>z)) throw std::runtime_error("command teleport requires x y z");
                world.placePlayer({x,y,z});
            } else if(command=="teleport") {
                float x,y,z;
                if(!(parser>>x>>y>>z)) throw std::runtime_error("teleport requires x y z");
                world.placePlayer({x,y,z});
            } else if(command=="camera-turn") {
                std::string direction; if(!(parser>>direction) || (direction!="A" && direction!="E")) throw std::runtime_error("camera-turn requires A or E");
                world.turnCameraForTest(direction=="A"?-1:1);
            } else if(command=="orbit") {
                std::string value; parser>>value;
                orbit=(value=="on");
                if(orbit) parser>>orbitRadius>>orbitHeight;
            } else if(command=="camera") {
                float x,y,z,tx,ty,tz;
                if(!(parser>>x>>y>>z>>tx>>ty>>tz)) throw std::runtime_error("camera requires eye and target");
                orbit=false;
                world.setCaptureCamera({x,y,z},{tx,ty,tz});
            } else if(command=="snapshot") {
                std::string name; if(!(parser>>name)) throw std::runtime_error("snapshot requires path");
                frame();
                const auto path=output/name;
                std::filesystem::create_directories(path.parent_path());
                gl.save(path);
            } else if(command=="gifshot") {
                std::string name;int ms;
                if(!(parser>>name>>ms) || ms<=0) throw std::runtime_error("gifshot requires path and positive duration");
                recordings.push_back({output/name,ms,{}});
            } else if(command=="assert") {
                std::string property,comparison;
                if(!(parser>>property>>comparison)) throw std::runtime_error("assert requires property and comparison");
                if(property=="player.position") {
                    float x,y,z;
                    if(comparison!="==" || !(parser>>x>>y>>z)) throw std::runtime_error("assert player.position == x y z");
                    const auto actual=world.playerPosition();
                    if(std::abs(actual.x-x)>0.001f || std::abs(actual.y-y)>0.001f || std::abs(actual.z-z)>0.001f)
                        throw std::runtime_error("assert player.position failed at line "+std::to_string(i+1));
                } else if(property=="camera.yaw") {
                    float yaw;
                    if(comparison!="==" || !(parser>>yaw)) throw std::runtime_error("assert camera.yaw == degrees");
                    if(std::abs(world.cameraYawDegrees()-yaw)>.01f) throw std::runtime_error("assert camera.yaw failed at line "+std::to_string(i+1));
                } else throw std::runtime_error("Unknown inspectable property: "+property);
            } else if(command=="debug") {
                vlr::Services::EventCenter::ToggleDebugMode.trigger();
            } else {
                throw std::runtime_error("Unknown command at line "+std::to_string(i+1)+": "+command);
            }
        }
        int trailing=0;
        for(const auto& recording:recordings) trailing=std::max(trailing,recording.remaining);
        if(trailing>0) advance(trailing);
        for(auto& recording:recordings) {
            if(recording.frames.empty()) throw std::runtime_error("Empty GIF: "+recording.path.string());
            std::filesystem::create_directories(recording.path.parent_path());
            sparkle_test::saveAnimationGif(recording.frames,recording.path,tickMs);
        }
        return 0;
    } catch(const std::exception& error) {
        std::cerr<<error.what()<<'\n';
        return 1;
    }
}
} // namespace vlr::debug

#endif
