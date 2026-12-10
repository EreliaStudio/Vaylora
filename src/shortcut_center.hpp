#pragma once
#include "services/action_mapper.hpp"
#include "ui/widget.hpp"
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

	protected:
		void _updateState(spk::UpdateContext &, spk::DeviceContext &device) override
		{
			for (auto &b : _bindings)
			{
				const bool down = b.control->matches(device);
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
		void bind(const std::string &name, std::function<void()> action)
		{
			_bindings.push_back({&Services::ActionMapper.control(name), std::move(action)});
		}
	};
}
