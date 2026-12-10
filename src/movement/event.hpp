#pragma once
#include "math/vector3.hpp"

namespace spk
{
	class Entity3D;
}

namespace vlr::Movement
{
	struct Event
	{
		spk::Entity3D *entity;
		spk::Vector3Int source;
		spk::Vector3Int destination;
	};
}
