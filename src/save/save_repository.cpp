#include "save/save_repository.hpp"
#include "container/json/object.hpp"
#include "container/json/reader.hpp"
#include "type/uuid.hpp"
#include <algorithm>
#include <stdexcept>
#include <utility>

namespace vlr
{
	SaveRepository::SaveRepository(std::filesystem::path directory) :
		_directory(std::move(directory))
	{
	}

	SaveRepository::Catalog SaveRepository::list() const
	{
		Catalog result;
		if (!std::filesystem::exists(_directory))
		{
			return result;
		}
		for (const auto &file : std::filesystem::directory_iterator(_directory))
		{
			if (!file.is_regular_file() || file.path().extension() != ".json")
			{
				continue;
			}
			try
			{
				const auto document = spk::JSON::Loader::parseFile(file.path());
				const spk::JSON::Reader reader(document, file.path());
				const auto name = reader.optional<std::string>("name", file.path().stem().string());
				if (name.find_first_not_of(" \t\r\n") == std::string::npos)
				{
					throw std::invalid_argument("Empty save name");
				}
				(void)WorldConfiguration::load(file.path());
				result.entries.push_back({file.path(), name});
			} catch (const std::exception &)
			{
				++result.invalidCount;
			}
		}
		std::ranges::sort(result.entries, [](const Entry &left, const Entry &right) {
			return left.name == right.name ? left.path < right.path : left.name < right.name;
		});
		return result;
	}

	std::filesystem::path SaveRepository::create(const std::string &name, const WorldConfiguration &world) const
	{
		if (name.find_first_not_of(" \t\r\n") == std::string::npos)
		{
			throw std::invalid_argument("Empty save name");
		}
		world.validate();
		std::filesystem::create_directories(_directory);
		auto path = _directory / (spk::UUID::generate().toString() + ".json");
		while (std::filesystem::exists(path))
		{
			path = _directory / (spk::UUID::generate().toString() + ".json");
		}
		auto document = spk::JSON::Value::object();
		document["name"] = name;
		document["schemaVersion"] = 1;
		document["size"] = spk::JSON::Value::array();
		document["size"].pushBack(world.size.x);
		document["size"].pushBack(world.size.y);
		document["verticalRange"] = spk::JSON::Value::array();
		document["verticalRange"].pushBack(world.minY);
		document["verticalRange"].pushBack(world.maxY);
		document["macroCellSize"] = world.macroCellSize;
		document["landmassCount"] = world.landmassCount;
		document["oceanBorderChunks"] = world.oceanBorderChunks;
		document["seaLevel"] = world.seaLevel;
		document["plateauHeight"] = world.plateauHeight;
		document["flatShowcase"] = world.flatShowcase;
		document["loadRadius"] = world.loadRadius;

		auto temporary = path;
		temporary += ".tmp";
		try
		{
			document.saveToFile(temporary);
			std::filesystem::rename(temporary, path);
		} catch (...)
		{
			std::error_code error;
			std::filesystem::remove(temporary, error);
			throw;
		}
		return path;
	}
}
