#pragma once
#include "services/action_mapper.hpp"
#include "ui/widget.hpp"
#include "input/device_context.hpp"
#include <functional>
#include <vector>
namespace vlr
{
	class ShortcutCenter final : public spk::Widget
	{
		struct Binding
		{
			const spk::ActionMapper::Control *control;
			std::function<void()> action;
			bool down = false;
		};
		std::vector<Binding> _bindings;
#ifdef VLR_ENABLE_MACROS
		const spk::Keyboard *_inputOverride = nullptr;
		spk::Mouse _neutralMouse;
#endif

	protected:
		void _updateState(spk::UpdateContext &, spk::DeviceContext &device) override
		{
#ifdef VLR_ENABLE_MACROS
			const spk::DeviceContext input{_inputOverride ? *_inputOverride : device.keyboard, _inputOverride ? _neutralMouse : device.mouse};
#else
			const auto &input = device;
#endif
			for (auto &b : _bindings)
			{
				const bool down = b.control->matches(input);
				const bool trigger = down && !b.down;
				b.down = down;
				if (trigger)
				{
					b.action();
				}
			}
		}

	public:
		explicit ShortcutCenter(spk::Widget *parent) :
			Widget("Shortcut center", parent)
		{
			activate();
		}
#ifdef VLR_ENABLE_MACROS
		void setInputOverride(const spk::Keyboard *keyboard)
		{
			_inputOverride = keyboard;
		}
#endif
		void bind(const std::string &name, std::function<void()> action)
		{
			_bindings.push_back({&Services::ActionMapper.control(name), std::move(action)});
		}
	};
}
