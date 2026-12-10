#pragma once
#include "input/device_context.hpp"
#include <map>
#include <string>
#include <variant>
#include <vector>
namespace spk
{
	struct ActionInput
	{
		struct Key
		{
			Keyboard::Key key;
			InputState status;
		};
		struct Button
		{
			Mouse::Button button;
			InputState status;
		};
		using Mapping = std::vector<std::vector<std::variant<Key, Button>>>;
	};
	class ActionMapper
	{
	public:
		class Control
		{
			friend class ActionMapper;
			ActionInput::Mapping _mapping;

		public:
			bool matches(const DeviceContext &) const;
		};

	private:
		std::map<std::string, Control> _controls;

	public:
		Control &addControl(const std::string &, ActionInput::Mapping);
		Control &control(const std::string &);
		void changeControl(const std::string &, ActionInput::Mapping);
	};
}
