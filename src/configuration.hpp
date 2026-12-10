#pragma once

#include <filesystem>
#include <stdexcept>
#include <string>
#include "container/json/reader.hpp"

namespace vlr
{
    struct Configuration
    {
        std::filesystem::path i18n = "resources/i18n/en.json";
        std::filesystem::path world = "resources/config/world.json";

        void save(const std::filesystem::path& path) const
        {
            if (!path.parent_path().empty())
                std::filesystem::create_directories(path.parent_path());

            auto document = spk::JSON::Value::object();
            document["i18n"] = i18n.generic_string();
            document["world"] = world.generic_string();
            document.saveToFile(path);
        }

        static void InitializeDefault(const std::filesystem::path& path)
        {
            if (!std::filesystem::exists(path))
                Configuration{}.save(path);
        }

        static Configuration load(const std::filesystem::path& path)
        {
            const auto document = spk::JSON::Loader::parseFile(path);
            const spk::JSON::Reader reader(document, path);
            Configuration configuration;
            configuration.i18n = reader.optional<std::string>(
                "i18n", configuration.i18n.generic_string());
            configuration.world = reader.optional<std::string>("world",configuration.world.generic_string());
            if (configuration.world.empty()) throw std::invalid_argument("World configuration path cannot be empty");
            if (configuration.i18n.empty())
                throw std::invalid_argument("Configuration i18n path cannot be empty");
            return configuration;
        }
    };
}
