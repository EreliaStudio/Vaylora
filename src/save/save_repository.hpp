#pragma once

#include "world/world_configuration.hpp"
#include <filesystem>
#include <string>
#include <vector>

namespace vlr
{
	class SaveRepository
	{
	public:
		struct Entry
		{
			std::filesystem::path path;
			std::string name;
		};

		struct Catalog
		{
			std::vector<Entry> entries;
			std::size_t invalidCount = 0;
		};

	private:
		std::filesystem::path _directory;

	public:
		explicit SaveRepository(std::filesystem::path directory);
		[[nodiscard]] Catalog list() const;
		[[nodiscard]] std::filesystem::path create(const std::string &name, const WorldConfiguration &world) const;
	};
}
