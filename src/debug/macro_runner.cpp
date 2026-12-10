#ifdef VLR_ENABLE_MACROS
#	include "debug/macro_runner.hpp"
#	include "game_widget.hpp"
#	include "input/device_context.hpp"
#	include "sparkle_test.hpp"
#	include "sparkle_test/gif_comparison.hpp"
#	include "sparkle_test/test_file_utils.hpp"
#	include <algorithm>
#	include <chrono>
#	include <filesystem>
#	include <iostream>
#	include <stdexcept>
#	include <thread>
#	include <vector>

namespace vlr::debug
{
	namespace
	{
		constexpr auto MaximumUpdate = std::chrono::milliseconds(16);
		constexpr int GifFrameMs = 40;

		struct Recording
		{
			std::filesystem::path path;
			int duration = 0;
			int elapsed = 0;
			int nextFrame = GifFrameMs;
			bool wholeGame = false;
			std::vector<sparkle_test::FramebufferImage> frames;
		};
	}

	int runMacro(const std::filesystem::path &macroFile, const std::filesystem::path &output, const std::filesystem::path &worldConfig)
	{
		try
		{
			std::filesystem::create_directories(output);
			auto &gl = sparkle_test::OpenGLTestContext::instance();
			gl.reset(vlr::Resolution);
			Configuration configuration;
			configuration.world = worldConfig;
			sparkle_test::TemporaryDirectory saves;
			GameWidget game(nullptr, configuration, {}, [] {}, saves.path());
			auto &macro = game.macro();
			auto &profiler = spk::Profiler::defaultProfiler();
			std::vector<Recording> recordings;
			spk::Keyboard keyboard;
			spk::Mouse mouse;
			spk::DeviceContext device{keyboard, mouse};
			MacroRuntime::Duration time{};

			const auto render = [&](bool wholeGame) {
				auto *world = game.world();
				if (!wholeGame && (world == nullptr || !world->ready()))
				{
					throw std::runtime_error("Cannot capture an unloaded world");
				}
				gl.reset(vlr::Resolution);
				if (world != nullptr)
				{
					world->refreshScene();
				}
				spk::RenderSnapshot::Builder builder;
				if (wholeGame)
				{
					game.buildRenderSnapshot(builder);
				}
				else
				{
					world->buildRenderSnapshot(builder);
				}
				builder.build().execute(gl.renderContext());
				gl.requireNoErrors();
			};
			game.setCaptureHandlers([&](const std::string &name, bool wholeGame) {
				render(wholeGame);
				const auto path = output / name;
				std::filesystem::create_directories(path.parent_path());
				gl.save(path);
			}, [&](const std::string &name, int milliseconds, bool wholeGame) {
				render(wholeGame);
				recordings.push_back({output / name, milliseconds, 0, GifFrameMs, wholeGame, {gl.capture()}});
			});
			const auto advance = [&](MacroRuntime::Duration delta, int loadingMilliseconds = 0) {
				time += delta;
				spk::UpdateContext context{time, delta, profiler};
				game.updateState(context, device);
				const auto milliseconds = static_cast<int>(std::chrono::duration_cast<std::chrono::milliseconds>(delta).count());

				for (auto &recording : recordings)
				{
					if (recording.elapsed >= recording.duration)
					{
						continue;
					}
					recording.elapsed += milliseconds + (recording.wholeGame ? loadingMilliseconds : 0);
					if (recording.elapsed >= recording.nextFrame && recording.nextFrame < recording.duration)
					{
						render(recording.wholeGame);
						recording.frames.push_back(gl.capture());
						recording.nextFrame += GifFrameMs;
					}
				}
			};

			macro.start(macroFile);
			advance({});
			while (macro.busy())
			{
				if (macro.awaitingCondition())
				{
					advance({}, static_cast<int>(MaximumUpdate.count()));
					std::this_thread::sleep_for(std::chrono::milliseconds(1));
				}
				else if (macro.remainingWait() > MacroRuntime::Duration::zero())
				{
					const auto delta = std::min<MacroRuntime::Duration>(MaximumUpdate, macro.remainingWait());
					advance(delta);
					advance({});
				}
				else
				{
					advance({});
				}
			}
			if (!macro.error().empty())
			{
				throw std::runtime_error(macro.error());
			}
			for (auto &recording : recordings)
			{
				while (recording.elapsed < recording.duration)
				{
					advance(std::chrono::milliseconds(std::min<int>(MaximumUpdate.count(), recording.duration - recording.elapsed)));
				}
				std::filesystem::create_directories(recording.path.parent_path());
				sparkle_test::saveAnimationGif(recording.frames, recording.path, GifFrameMs);
			}
			return 0;
		} catch (const std::exception &error)
		{
			std::cerr << error.what() << '\n';
			return 1;
		}
	}
}
#endif
