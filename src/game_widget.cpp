#include "game_widget.hpp"
#include "core/context/update_context.hpp"
#include "input/device_context.hpp"
#include "services/action_mapper.hpp"
#include "services/macro_event_service.hpp"
#include <exception>
#ifdef VLR_ENABLE_MACROS
#	include <cmath>
#	include <stdexcept>
#endif
#include <utility>

namespace vlr
{
	GameWidget::GameWidget(spk::Widget *parent, Configuration &configuration, const std::filesystem::path &configurationPath, std::function<void()> quit, const std::filesystem::path &saveDirectory) :
		spk::Widget("Game", parent),
		_menu(this, configuration, configurationPath, [this](std::filesystem::path path) { _pendingWorld = std::move(path); }, std::move(quit), saveDirectory)
#ifdef VLR_ENABLE_MACROS
		, _console(this, [this](std::string command) { if (_injectingClick)
			{
				_macro.submitInjected(std::move(command));
			}
			else
			{
				_macro.submit(std::move(command));
			} }),
		_macro([this](const std::string &message) { _console.append(message); })
#endif
	{
#ifdef VLR_ENABLE_MACROS
		_registerCommands();
#endif
		setGeometry(parent ? parent->geometry().atOrigin() : spk::Rect2D{.anchor = {0, 0}, .size = Resolution});
		activate();
	}

	void GameWidget::_onGeometryChange()
	{
		_menu.setGeometry(geometry().atOrigin());
#ifdef VLR_ENABLE_MACROS
		_console.setGeometry({.anchor = {0, 0}, .size = {geometry().width, geometry().height / 2}});
#endif
		if (_world)
		{
			_world->setGeometry(geometry().atOrigin());
		}
	}

	void GameWidget::_updateState(spk::UpdateContext &)
	{
		_loadPendingWorld();
	}

	void GameWidget::_loadPendingWorld()
	{
		if (!_pendingWorld)
		{
			return;
		}
		const auto path = std::exchange(_pendingWorld, std::nullopt);
		try
		{
			auto world = std::make_unique<WorldWidget>(this, *path);
			_world = std::move(world);
			_world->setGeometry(geometry().atOrigin());
			_menu.deactivate();
		} catch (const std::exception &)
		{
			_world.reset();
			VLR_MACRO_EVENT("world.load-failed");
			_menu.activate();
			_menu.showLoadError();
		}
	}
#ifdef VLR_ENABLE_MACROS
	namespace
	{
		float number(const std::string &value)
		{
			std::size_t read = 0;
			const float result = std::stof(value, &read);
			if (read != value.size() || !std::isfinite(result))
			{
				throw std::runtime_error("Invalid numeric value: " + value);
			}
			return result;
		}

		spk::Vector3 vector(const std::vector<std::string> &values, std::size_t offset = 0)
		{
			return {number(values.at(offset)), number(values.at(offset + 1)), number(values.at(offset + 2))};
		}
	}

	WorldWidget &GameWidget::_requireWorld()
	{
		if (!_world || !_world->ready())
		{
			throw std::runtime_error("No ready game world");
		}
		return *_world;
	}

	void GameWidget::_registerCommands()
	{
		using Invocation = spk::CommandParser::Invocation;
		auto &parser = _macro.parser();
		_macro.setCancelHandler([this] {
			if (_world)
			{
				_world->cancelTeleport();
			}
		});
		parser.addCommand({"click-widget", "Click the visible center of a widget path", {{"widget", "Widget path"}}, [this](const Invocation &invocation) {
								const auto &path = invocation.get("widget").front();
								if (!path.starts_with("debug-console/"))
								{
									_console.deactivate();
								}
								_injectingClick = true;
								try
								{
									_widgetInput.clickWidget(path);
								} catch (...)
								{
									_injectingClick = false;
									throw;
								}
								_injectingClick = false;
							}});
		parser.addCommand({"click-at", "Click game-relative pixel coordinates", {{"position", "X Y", 2}}, [this](const Invocation &invocation) {
								const auto &position = invocation.get("position");
								const auto parse = [](const std::string &value) {
									std::size_t length = 0;
									const int result = std::stoi(value, &length);
									if (length != value.size() || result < 0)
									{
										throw std::runtime_error("Invalid mouse coordinate: " + value);
									}
									return result;
								};
								_console.deactivate();
								_widgetInput.clickAt({parse(position.at(0)), parse(position.at(1))});
							}});
		parser.addCommand({"type-text", "Send text input to the focused widget", {{"text", "Text"}}, [this](const Invocation &invocation) {
								_widgetInput.typeText(_macro.literalArgument().value_or(invocation.get("text").front()), _macro.keyboard());
							}});
		parser.addCommand({"teleport", "Move the player to a loaded surface", {{"position", "X Y Z", 3}}, [this](const Invocation &invocation) {
								_requireWorld().requestTeleport(vector(invocation.get("position")));
								_macro.waitUntil([this] { return _requireWorld().completeTeleport(); });
							}});
		parser.addCommand({"camera", "Set capture camera", {{"pose", "Eye X Y Z and target X Y Z", 6}}, [this](const Invocation &invocation) {
								const auto &pose = invocation.get("pose");
								_requireWorld().setCaptureCamera(vector(pose), vector(pose, 3));
							}});
		parser.addCommand({"assert", "Check an observable game value", {{"property", "Property"}, {"comparison", "Comparison"}, {"expected", "Expected values"}, {"y", "Y", 1, {}, true}, {"z", "Z", 1, {}, true}}, [this](const Invocation &invocation) {
								const auto &property = invocation.get("property").front();
								if (invocation.get("comparison").front() != "==")
								{
									throw std::runtime_error("Unsupported assertion comparison");
								}
								auto &world = _requireWorld();
								const auto expected = number(invocation.get("expected").front());
								if (property == "player.position")
								{
									const auto actual = world.playerPosition();
									if (std::abs(actual.x - expected) > 0.001f || std::abs(actual.y - number(invocation.get("y").front())) > 0.001f ||
										std::abs(actual.z - number(invocation.get("z").front())) > 0.001f)
									{
										throw std::runtime_error("Assertion failed: player.position");
									}
								}
								else if (property == "camera.yaw")
								{
									if (std::abs(world.cameraYawDegrees() - expected) > 0.01f)
									{
										throw std::runtime_error("Assertion failed: camera.yaw");
									}
								}
								else
								{
									throw std::runtime_error("Unknown inspectable property: " + property);
								}
							}});
		const auto captureSnapshot = [this](const Invocation &invocation, bool wholeGame) {
			if (_snapshot)
			{
				_snapshot(invocation.get("file").front(), wholeGame);
			}
			else
			{
				_macro.log("Snapshot skipped: capture is available in the automated test runner only");
			}
		};
		parser.addCommand({"snapshot", "Capture the world as a PNG", {{"file", "Capture path"}}, [captureSnapshot](const Invocation &invocation) {
								captureSnapshot(invocation, false);
							}});
		parser.addCommand({"snapshot-ui", "Capture the entire game including menus and HUD", {{"file", "Capture path"}}, [captureSnapshot](const Invocation &invocation) {
								captureSnapshot(invocation, true);
							}});
		const auto captureGif = [this](const Invocation &invocation, bool wholeGame) {
			const auto duration = number(invocation.get("ms").front());
			if (duration <= 0 || duration > 3600000 || std::floor(duration) != duration)
			{
				throw std::runtime_error("Invalid recording duration");
			}
			if (_gifshot)
			{
				_gifshot(invocation.get("file").front(), static_cast<int>(duration), wholeGame);
			}
			else
			{
				_macro.log("GIF skipped: capture is available in the automated test runner only");
			}
		};
		parser.addCommand({"gifshot", "Record the world during automated testing", {{"file", "Capture path"}, {"ms", "Duration"}}, [captureGif](const Invocation &invocation) {
								captureGif(invocation, false);
							}});
		parser.addCommand({"gifshot-ui", "Record the entire game including menus and HUD", {{"file", "Capture path"}, {"ms", "Duration"}}, [captureGif](const Invocation &invocation) {
								captureGif(invocation, true);
							}});

	}

	void GameWidget::_updateState(spk::UpdateContext &context, spk::DeviceContext &device)
	{
		const spk::DeviceContext simulated{_macro.keyboard(), device.mouse};
		const auto &toggle = Services::ActionMapper.control("ToggleConsole");
		const bool down = toggle.matches(device) || (_macro.busy() && toggle.matches(simulated));
		if (down && !_consoleKeyDown)
		{
			_console.toggle();
		}
		_consoleKeyDown = down;
		_macro.update(_previousDelta);
		_loadPendingWorld();
		if (_world)
		{
			_world->setInputOverride(_macro.busy() ? &_macro.keyboard() : (_console.isActive() ? &_neutralKeyboard : nullptr));
		}
		_previousDelta = context.deltaTime;
	}

	debug::MacroRuntime &GameWidget::macro() noexcept
	{
		return _macro;
	}

	WorldWidget *GameWidget::world() noexcept
	{
		return _world.get();
	}

	void GameWidget::setCaptureHandlers(std::function<void(const std::string &, bool)> snapshot, std::function<void(const std::string &, int, bool)> gifshot)
	{
		_snapshot = std::move(snapshot);
		_gifshot = std::move(gifshot);
	}
#endif
}
