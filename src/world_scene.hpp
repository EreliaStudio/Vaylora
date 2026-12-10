#pragma once
#include "graphics/image.hpp"
#include "graphics/palette.hpp"
#include "graphics/sprite_sheet.hpp"
#include "movement/system.hpp"
#include "player.hpp"
#include "rendering/engine/engine.hpp"
#include "world/world.hpp"
#include <filesystem>
#include <memory>
#include <vector>

namespace vlr
{
	inline constexpr spk::Vector2UInt Resolution{960, 540};

	class WorldScene
	{
		spk::SpriteSheet _atlas;
		spk::Palette _palette;
		std::unique_ptr<World> _world;
		spk::Engine _engine;
		spk::Entity3D _light{"light"};
		spk::Image _skyTexture;
		spk::Entity3D _skyEntity{"sky"};
		std::vector<std::unique_ptr<Entity>> _objects;
		Player *_player = nullptr;
		Movement::System *_movementSystem = nullptr;
		World::StreamingSystem *_streaming = nullptr;
		bool _actorsReady = false;
#ifdef VLR_ENABLE_MACROS
		std::unique_ptr<spk::Entity3D> _teleportObserver;
#endif
		spk::World::ChunkCollection<Chunk>::EditionContract _chunkEdition;

		void _add(std::unique_ptr<Entity> object, const spk::Vector3 &position, const spk::Mesh3D &mesh, const spk::RGB &color);
		void _loadTerrain(const std::filesystem::path &worldConfig);
		void _initializeActors();
		void _bindChunk(const spk::World::ChunkCoordinate &coordinate);

	public:
		explicit WorldScene(const std::filesystem::path &worldConfig);
		void updateState(spk::UpdateContext &context, const spk::DeviceContext &device);
		[[nodiscard]] spk::Engine &engine() noexcept;
		[[nodiscard]] Player &player() noexcept;
		[[nodiscard]] const Player &player() const noexcept;
		[[nodiscard]] const World &world() const noexcept;
#ifdef VLR_ENABLE_MACROS
		[[nodiscard]] bool ready() const noexcept;
		void requestTeleport(const spk::Vector3 &position);
		[[nodiscard]] bool completeTeleport();
		void cancelTeleport();
		void waitForInitialWorld();
		void placePlayer(const spk::Vector3 &position);
#endif
	};
}
