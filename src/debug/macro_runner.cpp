#ifdef VLR_ENABLE_MACROS
#	include "input/device_context.hpp"
#	include "sparkle_test.hpp"
#	include "sparkle_test/gif_comparison.hpp"
#	include "world_widget.hpp"
#	include <algorithm>
#	include <chrono>
#	include <cmath>
#	include <filesystem>
#	include <fstream>
#	include <iostream>
#	include <sstream>
#	include <stdexcept>
#	include <string>
#	include <string_view>
#	include <vector>

// Macro time is simulated time. Updates are at most 16 ms, including partial intervals.
namespace vlr::debug
{
	int runMacro(const std::filesystem::path &macroFile, const std::filesystem::path &output, const std::filesystem::path &worldConfig)
	{
		try
		{
			std::filesystem::create_directories(output);
			auto &gl = sparkle_test::OpenGLTestContext::instance();
			gl.reset(vlr::Resolution);

			std::ifstream input(macroFile);
			if (!input)
			{
				throw std::runtime_error("Cannot open macro: " + macroFile.string());
			}
			std::vector<std::string> lines;
			for (std::string line; std::getline(input, line);)
			{
				lines.push_back(line);
			}
			vlr::WorldWidget world(nullptr, worldConfig);
			world.waitForInitialWorld();
			auto &profiler = spk::Profiler::defaultProfiler();
			const auto render = [&] {
				gl.reset(vlr::Resolution);
				world.refreshScene();
				spk::RenderSnapshot::Builder builder;
				world.buildRenderSnapshot(builder);
				builder.build().execute(gl.renderContext());
				gl.requireNoErrors();
			};
			struct Recording
			{
				std::filesystem::path path;
				int duration = 0;
				int elapsed = 0;
				int nextFrame = 40;
				std::vector<sparkle_test::FramebufferImage> frames;
			};
			std::vector<Recording> recordings;
			spk::Keyboard keyboard;
			spk::Mouse mouse;
			spk::DeviceContext device{keyboard, mouse};
			std::chrono::steady_clock::duration simulatedTime{};
			constexpr int maximumUpdateMs = 16;
			// GIF delays are in centiseconds. Sample at 25 FPS independently of simulation ticks.
			constexpr int gifFrameMs = 40;
			const auto frame = [&] {
				render();
			};
			const auto advance = [&](int milliseconds) {
				if (milliseconds < 0)
				{
					throw std::runtime_error("Negative wait duration");
				}
				for (int elapsed = 0; elapsed < milliseconds;)
				{
					const int delta = std::min(maximumUpdateMs, milliseconds - elapsed);
					elapsed += delta;
					simulatedTime += std::chrono::milliseconds(delta);
					spk::UpdateContext context{simulatedTime, std::chrono::milliseconds(delta), profiler};
					world.updateState(context, device);
					bool rendered = false;
					for (auto &recording : recordings)
					{
						if (recording.elapsed < recording.duration)
						{
							recording.elapsed += delta;
							if (recording.elapsed >= recording.nextFrame && recording.nextFrame < recording.duration)
							{
								if (!rendered)
								{
									frame();
									rendered = true;
								}
								recording.frames.push_back(gl.capture());
								recording.nextFrame += gifFrameMs;
							}
						}
					}
				}
			};
			for (std::size_t i = 0; i < lines.size(); ++i)
			{
				std::istringstream parser(lines[i]);
				std::string command;
				parser >> command;
				if (command.empty() || command[0] == '#')
				{
					continue;
				}
				if (command == "wait")
				{
					int ms;
					if (!(parser >> ms))
					{
						throw std::runtime_error("wait requires milliseconds");
					}
					advance(ms);
				}
				else if (command == "pressKey" || command == "releaseKey")
				{
					std::string name;
					if (!(parser >> name))
					{
						throw std::runtime_error(command + " requires a key name");
					}
					const auto key = spk::fromString(std::string_view{name});
					if (!key || *key == spk::Keyboard::Unknown)
					{
						throw std::runtime_error("Unknown keyboard key: " + name);
					}
					keyboard[*key] = command == "pressKey" ? spk::InputState::Down : spk::InputState::Up;
				}
				else if (command == "command")
				{
					std::string subcommand;
					parser >> subcommand;
					if (subcommand != "teleport")
					{
						throw std::runtime_error("Unsupported command: " + subcommand);
					}
					float x;
					float y;
					float z;
					if (!(parser >> x >> y >> z))
					{
						throw std::runtime_error("command teleport requires x y z");
					}
					world.placePlayer({x, y, z});
				}
				else if (command == "teleport")
				{
					float x;
					float y;
					float z;
					if (!(parser >> x >> y >> z))
					{
						throw std::runtime_error("teleport requires x y z");
					}
					world.placePlayer({x, y, z});
				}
				else if (command == "camera")
				{
					float x;
					float y;
					float z;
					float tx;
					float ty;
					float tz;
					if (!(parser >> x >> y >> z >> tx >> ty >> tz))
					{
						throw std::runtime_error("camera requires eye and target");
					}
					world.setCaptureCamera({x, y, z}, {tx, ty, tz});
				}
				else if (command == "snapshot")
				{
					std::string name;
					if (!(parser >> name))
					{
						throw std::runtime_error("snapshot requires path");
					}
					frame();
					const auto path = output / name;
					std::filesystem::create_directories(path.parent_path());
					gl.save(path);
				}
				else if (command == "gifshot")
				{
					std::string name;
					int ms;
					if (!(parser >> name >> ms) || ms <= 0)
					{
						throw std::runtime_error("gifshot requires path and positive duration");
					}
					frame();
					recordings.push_back({output / name, ms, 0, gifFrameMs, {gl.capture()}});
				}
				else if (command == "assert")
				{
					std::string property;
					std::string comparison;
					if (!(parser >> property >> comparison))
					{
						throw std::runtime_error("assert requires property and comparison");
					}
					if (property == "player.position")
					{
						float x;
						float y;
						float z;
						if (comparison != "==" || !(parser >> x >> y >> z))
						{
							throw std::runtime_error("assert player.position == x y z");
						}
						const auto actual = world.playerPosition();
						if (std::abs(actual.x - x) > 0.001f || std::abs(actual.y - y) > 0.001f || std::abs(actual.z - z) > 0.001f)
						{
							throw std::runtime_error("assert player.position failed at line " + std::to_string(i + 1) + ": expected (" + std::to_string(x) + ", " + std::to_string(y) + ", " + std::to_string(z) + "), actual (" + std::to_string(actual.x) + ", " + std::to_string(actual.y) + ", " + std::to_string(actual.z) + ")");
						}
					}
					else if (property == "camera.yaw")
					{
						float yaw;
						if (comparison != "==" || !(parser >> yaw))
						{
							throw std::runtime_error("assert camera.yaw == degrees");
						}
						if (std::abs(world.cameraYawDegrees() - yaw) > .01f)
						{
							throw std::runtime_error("assert camera.yaw failed at line " + std::to_string(i + 1));
						}
					}
					else
					{
						throw std::runtime_error("Unknown inspectable property: " + property);
					}
				}
				else
				{
					throw std::runtime_error("Unknown command at line " + std::to_string(i + 1) + ": " + command);
				}
			}
			int trailing = 0;
			for (const auto &recording : recordings)
			{
				trailing = std::max(trailing, recording.duration - recording.elapsed);
			}
			if (trailing > 0)
			{
				advance(trailing);
			}
			for (auto &recording : recordings)
			{
				if (recording.frames.empty())
				{
					throw std::runtime_error("Empty GIF: " + recording.path.string());
				}
				std::filesystem::create_directories(recording.path.parent_path());
				sparkle_test::saveAnimationGif(recording.frames, recording.path, gifFrameMs);
			}
			return 0;
		} catch (const std::exception &error)
		{
			std::cerr << error.what() << '\n';
			return 1;
		}
	}
} // namespace vlr::debug

#endif
