#include "debug/macro_runtime.hpp"

#ifdef VLR_ENABLE_MACROS
#	include <algorithm>
#	include <charconv>
#	include <stdexcept>
#	include <utility>

namespace vlr::debug
{
	namespace
	{
		constexpr std::size_t MaxDepth = 32;
		constexpr std::size_t CommandsPerUpdate = 64;
		constexpr auto ConditionTimeout = std::chrono::seconds(30);

		std::chrono::milliseconds milliseconds(const std::string &value)
		{
			int count = 0;
			const auto result = std::from_chars(value.data(), value.data() + value.size(), count);
			if (result.ec != std::errc{} || result.ptr != value.data() + value.size() || count < 0)
			{
				throw std::runtime_error("Invalid wait duration: " + value);
			}
			return std::chrono::milliseconds(count);
		}
	}

	MacroRuntime::MacroRuntime(Output output) :
		_output(std::move(output))
	{
		using Invocation = spk::CommandParser::Invocation;
		_parser.addCommand({"macro", "Execute a macro file", {{"file", "Path to a macro"}}, [this](const Invocation &invocation) {
								_open(_literalArgument.value_or(invocation.get("file").front()));
							}});
		_parser.addCommand({"wait", "Wait for simulation time", {{"ms", "Milliseconds"}}, [this](const Invocation &invocation) {
								_wait = milliseconds(invocation.get("ms").front());
							}});
		_parser.addCommand({"wait-event", "Wait for a named debug event", {{"name", "Event name"}, {"failure", "Optional failure event", 1, {}, true}}, [this](const Invocation &invocation) {
								const auto name = invocation.get("name").front();
								const auto failure = invocation.parameters.find("failure");
								const auto failureName = failure == invocation.parameters.end() ? std::string{} : failure->second.front();
								if (name.empty() || name == failureName)
								{
									throw std::runtime_error("Invalid event names");
								}
								waitUntil([this, name, failureName] {
									if (!failureName.empty() && Services::MacroEventService::consume(_eventCursor, failureName))
									{
										throw std::runtime_error("Received failure event: " + failureName);
									}
									return Services::MacroEventService::consume(_eventCursor, name);
								}, "event '" + name + "'");
							}});
		const auto keyCommand = [this](const Invocation &invocation, spk::InputState state) {
			const auto &name = invocation.get("key").front();
			const auto key = spk::fromString(std::string_view{name});
			if (!key || *key == spk::Keyboard::Unknown)
			{
				throw std::runtime_error("Unknown keyboard key: " + name);
			}
			_keyboard[*key] = state;
		};
		_parser.addCommand({"pressKey", "Hold a key", {{"key", "Key name"}}, [keyCommand](const Invocation &invocation) {
								keyCommand(invocation, spk::InputState::Down);
							}});
		_parser.addCommand({"releaseKey", "Release a key", {{"key", "Key name"}}, [keyCommand](const Invocation &invocation) {
								keyCommand(invocation, spk::InputState::Up);
							}});
		_parser.addCommand({"help", "List commands", {}, [this](const Invocation &) {
								log(_parser.help());
							}});
	}

	spk::CommandParser &MacroRuntime::parser() noexcept
	{
		return _parser;
	}

	void MacroRuntime::setCancelHandler(std::function<void()> cancel)
	{
		_cancel = std::move(cancel);
	}

	void MacroRuntime::log(const std::string &message) const
	{
		if (_output)
		{
			_output(message);
		}
	}

	void MacroRuntime::_open(const std::filesystem::path &path)
	{
		auto resolved = path;
		if (resolved.is_relative() && !_stack.empty())
		{
			resolved = _stack.back().path.parent_path() / resolved;
		}
		resolved = std::filesystem::canonical(resolved);
		if (_stack.size() >= MaxDepth || std::ranges::any_of(_stack, [&resolved](const Frame &frame) {
				return frame.path == resolved;
			}))
		{
			throw std::runtime_error("Recursive macro or maximum nesting exceeded: " + resolved.string());
		}
		std::ifstream stream(resolved);
		if (!stream)
		{
			throw std::runtime_error("Cannot open macro: " + resolved.string());
		}
		_stack.push_back({resolved, std::move(stream), 0});
		log("Macro: " + resolved.string());
	}

	void MacroRuntime::_clear()
	{
		_stack.clear();
		_commands.clear();
		_wait = {};
		_condition = {};
		_conditionDescription.clear();
		_eventCursor.clear();
		_literalArgument.reset();
		_keyboard = spk::Keyboard{};
		if (_cancel)
		{
			_cancel();
		}
	}

	void MacroRuntime::_fail(const std::string &message)
	{
		_error = _stack.empty() ? message : _stack.back().path.string() + ":" + std::to_string(_stack.back().line) + ": " + message;
		_clear();
		log(_error);
	}

	void MacroRuntime::start(const std::filesystem::path &path)
	{
		if (busy())
		{
			throw std::runtime_error("A macro is already running");
		}
		_error.clear();
		_eventCursor = Services::MacroEventService::snapshot();
		_open(path);
	}

	void MacroRuntime::submit(std::string command)
	{
		if (command == "/stop")
		{
			stop();
			return;
		}
		if (busy())
		{
			log("Macro running; use /stop to cancel");
			return;
		}
		_error.clear();
		_eventCursor = Services::MacroEventService::snapshot();
		_commands.push_back(std::move(command));
	}

	void MacroRuntime::submitInjected(std::string command)
	{
		if (!busy())
		{
			submit(std::move(command));
			return;
		}
		_commands.push_front(std::move(command));
	}

	const std::optional<std::string> &MacroRuntime::literalArgument() const noexcept
	{
		return _literalArgument;
	}

	void MacroRuntime::stop()
	{
		_clear();
		log("Macro stopped");
	}

	void MacroRuntime::waitUntil(std::function<bool()> condition, std::string description)
	{
		_condition = std::move(condition);
		_conditionDescription = std::move(description);
		_deadline = std::chrono::steady_clock::now() + ConditionTimeout;
	}

	void MacroRuntime::_execute(std::string line)
	{
		const auto first = line.find_first_not_of(" \t\r\n");
		if (first == std::string::npos || line[first] == '#')
		{
			return;
		}
		line.erase(0, first);
		if (line.starts_with("command "))
		{
			line.erase(0, 8);
		}
		if (!line.starts_with('/'))
		{
			line.insert(0, "/");
		}
		constexpr std::string_view MacroPrefix = "/macro --file=";
		if (line.starts_with(MacroPrefix))
		{
			auto path = line.substr(MacroPrefix.size());
			const auto last = path.find_last_not_of(" \t\r\n");
			if (last == std::string::npos)
			{
				throw std::runtime_error("Macro requires a file path");
			}
			path.erase(last + 1);
			if (path.size() >= 2 && path.front() == '"' && path.back() == '"')
			{
				path = path.substr(1, path.size() - 2);
			}
			_literalArgument = std::move(path);
			line = "/macro --file=path";
		}
		constexpr std::string_view TextPrefix = "/type-text --text=";
		if (line.starts_with(TextPrefix))
		{
			_literalArgument = line.substr(TextPrefix.size());
			if (_literalArgument->ends_with('\r'))
			{
				_literalArgument->pop_back();
			}
			line = "/type-text --text=literal";
		}
		const auto result = _parser.execute(line);
		_literalArgument.reset();
		if (result.status == spk::CommandParser::Status::HelpRequested)
		{
			log(_parser.help(result.command));
		}
		else if (result.status != spk::CommandParser::Status::Accepted)
		{
			throw std::runtime_error("Invalid command: " + line + " (" + result.parameter + ")");
		}
	}

	void MacroRuntime::update(Duration elapsed)
	{
		if (!busy())
		{
			return;
		}
		try
		{
			_wait = std::max(Duration::zero(), _wait - elapsed);
			if (_wait > Duration::zero())
			{
				return;
			}
			if (_condition)
			{
				if (!_condition())
				{
					if (std::chrono::steady_clock::now() >= _deadline)
					{
						throw std::runtime_error("Timed out waiting for " + _conditionDescription);
					}
					return;
				}
				_condition = {};
				_conditionDescription.clear();
			}
			for (std::size_t count = 0; count < CommandsPerUpdate && _wait == Duration::zero() && !_condition; ++count)
			{
				if (!_commands.empty())
				{
					auto command = std::move(_commands.front());
					_commands.pop_front();
					_execute(std::move(command));
				}
				else if (!_stack.empty())
				{
					std::string line;
					if (std::getline(_stack.back().stream, line))
					{
						++_stack.back().line;
						_execute(std::move(line));
					}
					else
					{
						if (!_stack.back().stream.eof())
						{
							throw std::runtime_error("Failed to read macro");
						}
						_stack.pop_back();
					}
				}

				else
				{
					break;
				}
			}
			if (!busy())
			{
				_keyboard = spk::Keyboard{};
				_eventCursor.clear();
				log("Command sequence finished");
			}
		} catch (const std::exception &error)
		{
			_fail(error.what());
		}
	}

	bool MacroRuntime::busy() const noexcept
	{
		return !_stack.empty() || !_commands.empty() || _wait > Duration::zero() || static_cast<bool>(_condition);
	}

	bool MacroRuntime::awaitingCondition() const noexcept
	{
		return static_cast<bool>(_condition);
	}

	MacroRuntime::Duration MacroRuntime::remainingWait() const noexcept
	{
		return _wait;
	}

	const spk::Keyboard &MacroRuntime::keyboard() const noexcept
	{
		return _keyboard;
	}

	const std::string &MacroRuntime::error() const noexcept
	{
		return _error;
	}
}
#endif
