#pragma once
#include "engine/system.hpp"
#include "movement/component.hpp"
#include <map>

namespace vlr
{
	class World;
}

namespace vlr::Movement
{
	class System final : public spk::System
	{
		struct Entry
		{
			Component &movement;
			spk::Vector3 direction{};
			spk::LifeCycle::DestructionContract destruction;
			spk::Entity::OnComponentEditionContract removal;
			spk::Entity::OnContextEditionContract context;
		};

		World &_world;
		std::map<spk::Entity3D *, Entry> _entities;
		Services::EventCenter::EntityMovementRequestedContract _requested;
		Services::EventCenter::EntityMovementStartedContract _started;
		Services::EventCenter::EntityMovementFinishedContract _finished;

		bool _validateAndStart(spk::Entity3D &entity, Entry &entry);
		void _releaseEntity(spk::Entity3D *entity);

	protected:
		void _updateState(spk::UpdateContext &context) override;

	public:
		explicit System(World &world);
		~System() override;

		bool place(spk::Entity3D &entity, const spk::Vector3 &position);
		void remove(spk::Entity3D &entity);
	};
}
