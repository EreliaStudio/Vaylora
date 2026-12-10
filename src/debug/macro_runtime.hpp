#pragma once

#ifdef VLR_ENABLE_MACROS
#	include "input/keyboard.hpp"
#	include "services/macro_event_service.hpp"
#	include "system/command_parser.hpp"
#	include <chrono>
#	include <deque>
#	include <filesystem>
#	include <fstream>
#	include <functional>
#	include <optional>
#	include <string>
#	include <string_view>
#	include <vector>

namespace vlr::debug
{
	class MacroRuntime
	{
	public:
		using Duration = std::chrono::steady_clock::duration;
		using Output = std::function<void(const std::string &)>;

	private:
		struct Frame
		{
			std::filesystem::path path;
			std::ifstream stream;
			std::size_t line = 0;
		};

		spk::CommandParser _parser;
		spk::Keyboard _keyboard;
		std::vector<Frame> _stack;
		std::deque<std::string> _commands;
		Duration _wait{};
		std::function<bool()> _condition;
		std::string _conditionDescription;
		Services::MacroEventService::Cursor _eventCursor;
		std::chrono::steady_clock::time_point _deadline;
		Output _output;
		std::function<void()> _cancel;
		std::string _error;
		std::optional<std::string> _literalArgument;

		void _open(const std::filesystem::path &path);
		void _execute(std::string line);
		void _clear();
		void _fail(const std::string &message);

	public:
		explicit MacroRuntime(Output output = {});
		spk::CommandParser &parser() noexcept;
		void setCancelHandler(std::function<void()> cancel);
		void log(const std::string &message) const;
		void submit(std::string command);
		void submitInjected(std::string command);
		[[nodiscard]] const std::optional<std::string> &literalArgument() const noexcept;
		void start(const std::filesystem::path &path);
		void stop();
		void waitUntil(std::function<bool()> condition, std::string description = "game readiness");
		void update(Duration elapsed);
		[[nodiscard]] bool busy() const noexcept;
		[[nodiscard]] bool awaitingCondition() const noexcept;
		[[nodiscard]] Duration remainingWait() const noexcept;
		[[nodiscard]] const spk::Keyboard &keyboard() const noexcept;
		[[nodiscard]] const std::string &error() const noexcept;
	};
}
#endif
