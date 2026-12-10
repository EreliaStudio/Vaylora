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

TEST_F(MacroRuntimeTest, WaitEventIgnoresEarlierScenariosAndUnrelatedEvents)
{
	VLR_MACRO_EVENT("test.ready");
	std::ofstream(_directory / "event.macro") << "/wait-event --name=test.ready\n/pressKey D\n/wait 100\n";
	_runtime.start(_directory / "event.macro");
	_runtime.update(0ms);
	ASSERT_TRUE(_runtime.awaitingCondition());
	VLR_MACRO_EVENT("test.unrelated");
	_runtime.update(0ms);
	EXPECT_TRUE(_runtime.awaitingCondition());
	EXPECT_EQ(_runtime.keyboard()[spk::Keyboard::D], spk::InputState::Up);
	VLR_MACRO_EVENT("test.ready");
	_runtime.update(0ms);
	EXPECT_FALSE(_runtime.awaitingCondition());
	EXPECT_EQ(_runtime.keyboard()[spk::Keyboard::D], spk::InputState::Down);
}

TEST_F(MacroRuntimeTest, WaitEventConsumesBufferedOccurrencesOnceAcrossNestedMacros)
{
	_runtime.parser().addCommand({"signal", "Emit test events", {}, [](const spk::CommandParser::Invocation &) {
									VLR_MACRO_EVENT("test.buffered");
									VLR_MACRO_EVENT("test.buffered");
								}});
	std::ofstream(_directory / "child.macro") << "/wait-event --name=test.buffered\n";
	std::ofstream(_directory / "parent.macro") << "/signal\n/macro --file=child.macro\n/wait-event --name=test.buffered\n/wait-event --name=test.buffered\n";
	_runtime.start(_directory / "parent.macro");
	_runtime.update(0ms);
	for (int step = 0; step < 3; ++step)
	{
		_runtime.update(0ms);
	}
	ASSERT_TRUE(_runtime.awaitingCondition());
	VLR_MACRO_EVENT("test.buffered");
	_runtime.update(0ms);
	EXPECT_FALSE(_runtime.busy());
	EXPECT_TRUE(_runtime.error().empty());
}

TEST_F(MacroRuntimeTest, FailureEventAbortsWaitAndCancellationDiscardsOldEvents)
{
	_runtime.submit("/wait-event --name=test.success --failure=test.failure");
	_runtime.update(0ms);
	VLR_MACRO_EVENT("test.failure");
	_runtime.update(0ms);
	EXPECT_FALSE(_runtime.busy());
	EXPECT_NE(_runtime.error().find("test.failure"), std::string::npos);

	_runtime.submit("/wait-event --name=test.success");
	_runtime.update(0ms);
	VLR_MACRO_EVENT("test.success");
	_runtime.stop();
	_runtime.submit("/wait-event --name=test.success");
	_runtime.update(0ms);
	EXPECT_TRUE(_runtime.awaitingCondition());
	VLR_MACRO_EVENT("test.success");
	_runtime.update(0ms);
	EXPECT_FALSE(_runtime.busy());
	EXPECT_TRUE(_runtime.error().empty());
}
