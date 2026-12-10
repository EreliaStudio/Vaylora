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
			inline static spk::ContractProvider<> ToggleDebugMode;
			inline static spk::ContractProvider<> ToggleCameraMode;
			inline static spk::ContractProvider<> RequestPlayerJump;
			inline static spk::ContractProvider<spk::Entity3D *, spk::Vector3> EntityMovementRequested;
			inline static spk::ContractProvider<spk::Entity3D *, spk::Vector3> EntityMovementRejected;
			inline static spk::ContractProvider<EntityMovement> EntityMovementStarted;
			inline static spk::ContractProvider<EntityMovement> EntityMovementFinished;

			using ToggleDebugModeContract = decltype(ToggleDebugMode)::Contract;
			using ToggleCameraModeContract = decltype(ToggleCameraMode)::Contract;
			using RequestPlayerJumpContract = decltype(RequestPlayerJump)::Contract;
			using EntityMovementRequestedContract = decltype(EntityMovementRequested)::Contract;
			using EntityMovementRejectedContract = decltype(EntityMovementRejected)::Contract;
			using EntityMovementStartedContract = decltype(EntityMovementStarted)::Contract;
			using EntityMovementFinishedContract = decltype(EntityMovementFinished)::Contract;
		};
	}
}
