#pragma once
#include "input/action_mapper.hpp"

namespace vlr::Services
{
	class ActionMapperService final : public spk::ActionMapper
	{
	public:
		void load()
		{
			const auto bind = [this](const char *name, spk::Keyboard::Key key) {
				addControl(name, {{spk::ActionInput::Key{key, spk::InputState::Down}}});
			};
			bind("ToggleDebugScreen", spk::Keyboard::F7);
#ifdef VLR_ENABLE_MACROS
			bind("ToggleConsole", spk::Keyboard::F8);
#endif
			bind("MoveForward", spk::Keyboard::Z);
			bind("MoveBack", spk::Keyboard::S);
			bind("MoveLeft", spk::Keyboard::Q);
			bind("MoveRight", spk::Keyboard::D);
			bind("RotateCameraLeft", spk::Keyboard::A);
			bind("RotateCameraRight", spk::Keyboard::E);
			bind("ToggleCameraMode", spk::Keyboard::F);
		}
	};

	inline ActionMapperService ActionMapper;
}
