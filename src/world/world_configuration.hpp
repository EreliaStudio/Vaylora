#pragma once
#include "container/json/reader.hpp"
#include "math/vector2.hpp"
#include <array>
#include <cstdint>
#include <filesystem>
#include <limits>
#include <stdexcept>

namespace vlr
{
	struct WorldConfiguration
	{
		spk::Vector2UInt size{1024, 1024};
		std::uint32_t macroCellSize = 4;
		std::uint32_t landmassCount = 1;
		std::uint32_t oceanBorderChunks = 10;
		std::int32_t minY = -32;
		std::int32_t maxY = 100;
		std::int32_t seaLevel = 0;
		std::uint32_t plateauHeight = 5;
		bool flatShowcase = true;
		std::uint32_t loadRadius = 1;

		static WorldConfiguration load(const std::filesystem::path &path)
		{
			const auto document = spk::JSON::Loader::parseFile(path);
			const spk::JSON::Reader reader(document, path);
			WorldConfiguration config;
			const auto size = reader.optional<std::array<std::uint32_t, 2>>("size", {1024, 1024});
			config.size = {size[0], size[1]};
			const auto vertical = reader.optional<std::array<std::int32_t, 2>>("verticalRange", {-32, 100});
			config.minY = vertical[0];
			config.maxY = vertical[1];
			config.flatShowcase = reader.optional<bool>("flatShowcase", true);
			config.loadRadius = reader.optional<std::uint32_t>("loadRadius", 1);
			config.macroCellSize = reader.optional<std::uint32_t>("macroCellSize", 4);
			config.landmassCount = reader.optional<std::uint32_t>("landmassCount", 1);
			config.oceanBorderChunks = reader.optional<std::uint32_t>("oceanBorderChunks", 10);
			config.seaLevel = reader.optional<std::int32_t>("seaLevel", 0);
			config.plateauHeight = reader.optional<std::uint32_t>("plateauHeight", 5);
			if (config.size.x == 0 || config.size.y == 0 || config.size.x > 1000000 || config.size.y > 1000000 ||
				config.minY > -1 || config.maxY < 2 || config.macroCellSize == 0 || config.landmassCount == 0 ||
				config.plateauHeight == 0 || config.loadRadius == 0 || config.loadRadius > 4 || config.oceanBorderChunks > 1000)
			{
				throw std::invalid_argument("Invalid world configuration");
			}
			return config;
		}
	};
}
