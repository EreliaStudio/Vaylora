#pragma once
#include "system/translator.hpp"
#include <filesystem>

namespace vlr::Services
{
	class TranslatorService final : public spk::Translator
	{
	public:
		void load(const std::filesystem::path &catalog)
		{
			clear();
			append(catalog);
		}
	};

	inline TranslatorService Translator;
}
