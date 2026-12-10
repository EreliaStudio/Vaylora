#pragma once
#include "design_pattern/contract_provider.hpp"
#include "math/vector3.hpp"

namespace spk
{
	class Entity3D;
}

namespace vlr
{
	struct EntityMovement
	{
		spk::Entity3D *entity;
		spk::Vector3Int source;
		spk::Vector3Int destination;
	};

	namespace Services
	{
		class EventCenter final
		{
		public:
			EventCenter() = delete;
			inline static spk::ContractProvider<> ToggleDebugMode, ToggleCameraMode, RequestPlayerJump;
			inline static spk::ContractProvider<spk::Entity3D *, spk::Vector3> EntityMovementRequested, EntityMovementRejected;
			inline static spk::ContractProvider<spk::Entity3D *> EntityMovementReady;
			inline static spk::ContractProvider<EntityMovement> EntityMovementStarted, EntityMovementFinished;
		};
	}
}
