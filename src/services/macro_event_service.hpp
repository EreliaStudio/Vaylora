#pragma once

#ifdef VLR_ENABLE_MACROS
#	include "container/protected_data.hpp"
#	include <cstdint>
#	include <map>
#	include <string>
#	include <string_view>

namespace vlr::Services
{
	class MacroEventService final
	{
	public:
		using Cursor = std::map<std::string, std::uint64_t, std::less<>>;

	private:
		inline static spk::ProtectedData<Cursor> _events;

	public:
		MacroEventService() = delete;

		static void emit(std::string_view name)
		{
			auto events = _events.write();
			++(*events)[std::string(name)];
		}

		[[nodiscard]] static Cursor snapshot()
		{
			return *_events.read();
		}

		[[nodiscard]] static bool consume(Cursor &cursor, std::string_view name)
		{
			const auto events = _events.read();
			const auto event = events->find(name);
			if (event == events->end())
			{
				return false;
			}
			auto &consumed = cursor[std::string(name)];
			if (consumed >= event->second)
			{
				return false;
			}
			++consumed;
			return true;
		}
	};
}

#	define VLR_MACRO_EVENT(name) (::vlr::Services::MacroEventService::emit(name))
#else
#	define VLR_MACRO_EVENT(name) ((void)0)
#endif
