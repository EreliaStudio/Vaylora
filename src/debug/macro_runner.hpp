#pragma once
#ifdef VLR_ENABLE_MACROS
#	include <filesystem>
namespace vlr::debug
{
	int runMacro(const std::filesystem::path &file, const std::filesystem::path &output, const std::filesystem::path &worldConfig);
}
#endif
