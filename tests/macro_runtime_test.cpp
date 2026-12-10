#include "debug/macro_runtime.hpp"
#include "type/uuid.hpp"
#include <fstream>
#include <gtest/gtest.h>
#include <vector>

namespace
{
	using namespace std::chrono_literals;

	class MacroRuntimeTest : public testing::Test
	{
	protected:
		std::filesystem::path _directory = std::filesystem::temp_directory_path() / ("vaylora-macro-" + spk::UUID::generate().toString());
		std::vector<std::string> _messages;
		vlr::debug::MacroRuntime _runtime{[this](const std::string &message) { _messages.push_back(message); }};

		void SetUp() override
		{
			std::filesystem::create_directories(_directory);
		}

		void TearDown() override
		{
			_runtime.stop();
			std::error_code error;
			std::filesystem::remove_all(_directory, error);
		}
	};
}

TEST_F(MacroRuntimeTest, NestedMacrosSuspendAndResumeInOrder)
{
	std::ofstream(_directory / "parent.macro") << "/pressKey D\n/macro --file=child file.macro\n/releaseKey D\n";
	std::ofstream(_directory / "child file.macro") << "/wait 100\n";
	_runtime.start(_directory / "parent.macro");
	_runtime.update(0ms);
	EXPECT_TRUE(_runtime.busy());
	EXPECT_EQ(_runtime.keyboard()[spk::Keyboard::D], spk::InputState::Down);
	EXPECT_EQ(_runtime.remainingWait(), 100ms);
	_runtime.update(40ms);
	EXPECT_EQ(_runtime.remainingWait(), 60ms);
	EXPECT_EQ(_runtime.keyboard()[spk::Keyboard::D], spk::InputState::Down);
	_runtime.update(60ms);
	EXPECT_FALSE(_runtime.busy());
	EXPECT_EQ(_runtime.keyboard()[spk::Keyboard::D], spk::InputState::Up);
	EXPECT_TRUE(_runtime.error().empty());
}

TEST_F(MacroRuntimeTest, RejectsRecursionAndReleasesInput)
{
	std::ofstream(_directory / "recursive.macro") << "/pressKey D\n/macro --file=recursive.macro\n";
	_runtime.start(_directory / "recursive.macro");
	_runtime.update(0ms);
	EXPECT_FALSE(_runtime.busy());
	EXPECT_FALSE(_runtime.error().empty());
	EXPECT_EQ(_runtime.keyboard()[spk::Keyboard::D], spk::InputState::Up);
}

TEST_F(MacroRuntimeTest, WaitsForReadinessWithoutBlockingAndCanCancel)
{
	bool ready = false;
	_runtime.parser().addCommand({"ready", "Wait for readiness", {}, [&](const spk::CommandParser::Invocation &) {
									_runtime.waitUntil([&] { return ready; });
								}});
	std::ofstream(_directory / "ready.macro") << "/ready\n/pressKey E\n/wait 100\n";
	_runtime.start(_directory / "ready.macro");
	_runtime.update(0ms);
	EXPECT_TRUE(_runtime.awaitingCondition());
	_runtime.update(50ms);
	EXPECT_EQ(_runtime.keyboard()[spk::Keyboard::E], spk::InputState::Up);
	ready = true;
	_runtime.update(0ms);
	EXPECT_FALSE(_runtime.awaitingCondition());
	EXPECT_EQ(_runtime.keyboard()[spk::Keyboard::E], spk::InputState::Down);
	_runtime.stop();
	EXPECT_FALSE(_runtime.busy());
	EXPECT_EQ(_runtime.keyboard()[spk::Keyboard::E], spk::InputState::Up);
}
