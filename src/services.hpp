#pragma once
#include "configuration.hpp"
#include "services/action_mapper.hpp"
#include "services/event_center.hpp"
#include "services/translator.hpp"

namespace vlr::Services
{
	inline void load(const Configuration &configuration)
	{
		Translator.clear();
		Translator.append(configuration.i18n);
		const auto bind = [](const char *name, spk::Keyboard::Key key) {
			ActionMapper.addControl(name, {{spk::ActionInput::Key{key, spk::InputState::Down}}});
		};
		bind("ToggleDebugScreen", spk::Keyboard::F7);
		bind("MoveForward", spk::Keyboard::Z);
		bind("MoveBack", spk::Keyboard::S);
		bind("MoveLeft", spk::Keyboard::Q);
		bind("MoveRight", spk::Keyboard::D);
		bind("RotateCameraLeft", spk::Keyboard::A);
		bind("RotateCameraRight", spk::Keyboard::E);
		bind("ToggleCameraMode", spk::Keyboard::F);
	}
}
