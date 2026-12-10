#include "input/action_mapper.hpp"
#include <algorithm>
#include <type_traits>
#include <utility>
namespace spk
{
	bool ActionMapper::Control::matches(const DeviceContext &d) const
	{
		return std::ranges::any_of(_mapping, [&](const auto &group) {
			return !group.empty() && std::ranges::all_of(group, [&](const auto &c) {
				return std::visit([&](const auto &i) {
					if constexpr (std::is_same_v<std::decay_t<decltype(i)>, ActionInput::Key>)
					{
						return d.keyboard[i.key] == i.status;
					}
					else
					{
						return d.mouse[i.button] == i.status;
					}
				},
								  c);
			});
		});
	}
	ActionMapper::Control &ActionMapper::addControl(const std::string &n, ActionInput::Mapping m)
	{
		auto &c = _controls[n];
		c._mapping = std::move(m);
		return c;
	}
	ActionMapper::Control &ActionMapper::control(const std::string &n)
	{
		return _controls.at(n);
	}
	void ActionMapper::changeControl(const std::string &n, ActionInput::Mapping m)
	{
		control(n)._mapping = std::move(m);
	}
}
