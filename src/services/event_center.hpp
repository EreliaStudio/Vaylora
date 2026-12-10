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
			using SignalProvider = spk::ContractProvider<>;
			using MovementRequestProvider = spk::ContractProvider<spk::Entity3D *, spk::Vector3>;
			using MovementProvider = spk::ContractProvider<EntityMovement>;

			using ToggleDebugModeContract = SignalProvider::Contract;
			using ToggleCameraModeContract = SignalProvider::Contract;
			using RequestPlayerJumpContract = SignalProvider::Contract;
			using EntityMovementRequestedContract = MovementRequestProvider::Contract;
			using EntityMovementRejectedContract = MovementRequestProvider::Contract;
			using EntityMovementStartedContract = MovementProvider::Contract;
			using EntityMovementFinishedContract = MovementProvider::Contract;

			EventCenter() = delete;

			inline static SignalProvider ToggleDebugMode;
			inline static SignalProvider ToggleCameraMode;
			inline static SignalProvider RequestPlayerJump;
			inline static MovementRequestProvider EntityMovementRequested;
			inline static MovementRequestProvider EntityMovementRejected;
			inline static MovementProvider EntityMovementStarted;
			inline static MovementProvider EntityMovementFinished;
		};
	}
}
