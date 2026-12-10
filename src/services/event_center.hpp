#pragma once
#include "design_pattern/contract_provider.hpp"
#include "math/vector3.hpp"
namespace vlr::Services
{
	class EventCenter final
	{
	public:
		EventCenter() = delete;
		inline static spk::ContractProvider<> ToggleDebugMode, ToggleCameraMode, RequestPlayerJump;
		inline static spk::ContractProvider<const spk::Vector3 &> RequestPlayerMovement;
		inline static spk::ContractProvider<const spk::Vector3 &> PlayerMovementStarted, PlayerMovementFinished, PlayerMovementRejected;
	};
}
