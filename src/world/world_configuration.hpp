#pragma once
#include <cstdint>
#include <filesystem>
#include <stdexcept>
#include "container/json/reader.hpp"
#include "math/vector2.hpp"

namespace vlr {
struct WorldConfiguration {
    spk::Vector2UInt size{1024,1024};
    std::uint32_t macroCellSize=4;
    std::uint32_t landmassCount=1;
    std::uint32_t oceanBorderChunks=10;
    std::int32_t minY=-32, maxY=100, seaLevel=0;
    std::uint32_t plateauHeight=5;

    static WorldConfiguration load(const std::filesystem::path& path) {
        const auto document=spk::JSON::Loader::parseFile(path);
        const spk::JSON::Reader reader(document,path);
        WorldConfiguration config;
        config.macroCellSize=reader.optional<std::uint32_t>("macroCellSize",4);
        config.landmassCount=reader.optional<std::uint32_t>("landmassCount",1);
        config.oceanBorderChunks=reader.optional<std::uint32_t>("oceanBorderChunks",10);
        config.seaLevel=reader.optional<std::int32_t>("seaLevel",0);
        config.plateauHeight=reader.optional<std::uint32_t>("plateauHeight",5);
        if(config.macroCellSize==0 || config.landmassCount==0 || config.plateauHeight==0)
            throw std::invalid_argument("Invalid world configuration");
        return config;
    }
};
}
