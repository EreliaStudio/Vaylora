#include "save/save_repository.hpp"
#include "type/uuid.hpp"
#include <fstream>
#include <gtest/gtest.h>

namespace
{
	class SaveRepositoryTest : public testing::Test
	{
	protected:
		std::filesystem::path _directory = std::filesystem::temp_directory_path() / ("vaylora-save-" + spk::UUID::generate().toString());
		vlr::SaveRepository _repository{_directory};

		void TearDown() override
		{
			std::error_code error;
			std::filesystem::remove_all(_directory, error);
		}
	};
}

TEST_F(SaveRepositoryTest, CreatesIndependentWorldConfigurations)
{
	EXPECT_TRUE(_repository.list().entries.empty());
	vlr::WorldConfiguration world;
	world.size = {32, 48};
	world.flatShowcase = false;
	const auto first = _repository.create("First adventure", world);
	world.size = {64, 80};
	const auto second = _repository.create("First adventure", world);
	EXPECT_NE(first, second);
	EXPECT_EQ(vlr::WorldConfiguration::load(first).size, (spk::Vector2UInt{32, 48}));
	EXPECT_FALSE(vlr::WorldConfiguration::load(first).flatShowcase);
	EXPECT_EQ(vlr::WorldConfiguration::load(second).size, (spk::Vector2UInt{64, 80}));
	EXPECT_EQ(_repository.list().entries.size(), 2u);
}

TEST_F(SaveRepositoryTest, SkipsCorruptSavesAndRejectsInvalidCreation)
{
	std::filesystem::create_directories(_directory);
	std::ofstream(_directory / "broken.json") << "{";
	std::ofstream(_directory / "partial.tmp") << "{}";
	vlr::WorldConfiguration world;
	EXPECT_THROW((void)_repository.create(" ", world), std::invalid_argument);
	world.size.x = 0;
	EXPECT_THROW((void)_repository.create("Invalid", world), std::invalid_argument);
	const auto catalog = _repository.list();
	EXPECT_TRUE(catalog.entries.empty());
	EXPECT_EQ(catalog.invalidCount, 1u);
}
