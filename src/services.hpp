#pragma once
#include "configuration.hpp"
#include "services/action_mapper.hpp"
#include "services/event_center.hpp"
#include "services/translator.hpp"

namespace vlr::Services
{
	inline void load(const Configuration &configuration)
	{
		Translator.load(configuration.i18n);
		ActionMapper.load();
	}
}
