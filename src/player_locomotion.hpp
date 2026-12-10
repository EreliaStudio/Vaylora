#pragma once
#include <algorithm>
#include <chrono>
#include <cmath>
#include "engine/behaviour3d.hpp"
#include "core/context/update_context.hpp"
#include "world/world.hpp"
#include "movement/grid_movement.hpp"
#include "services/event_center.hpp"

namespace vlr {
class PlayerLocomotion final : public spk::Behaviour3D {
    World& _world;
    OccupancyRegistry::EntityId _entity;
    GridMovement _movementState;
    spk::Vector3 _start{}, _target{};
    float _edgeHeight=0.f;
    static constexpr auto Duration=std::chrono::milliseconds(250);
    spk::ContractProvider<const spk::Vector3&>::Contract _movement;
protected:
    void _updateState(spk::UpdateContext& context) override {
        if(!_movementState.isMoving()) return;
        _movementState.advance(std::chrono::duration<float>(context.deltaTime));
        const float p=_movementState.progress();
        const float t=p*p*(3.f-2.f*p);
        // Keep the visual feet on the sampled shared boundary of the two voxels.
        const float y=t<=.5f?std::lerp(_start.y,_edgeHeight,t*2.f):std::lerp(_edgeHeight,_target.y,(t-.5f)*2.f);
        owner()->transform().place({std::lerp(_start.x,_target.x,t),y,std::lerp(_start.z,_target.z,t)});
        if(!_movementState.isMoving()) {
            owner()->transform().place(_target);
            _world.occupancy().release(_movementState.sourceCell(),_entity);
            Services::EventCenter::PlayerMovementFinished.trigger(_target);
        }
    }
public:
    bool moving() const noexcept {return _movementState.isMoving();}
    void reset() noexcept {
        _movementState.reset();
        _world.occupancy().releaseAll(_entity);
    }
    bool occupy(const spk::Vector3& position) {
        const auto* cell=_world.surfaceAt(position);
        return cell && _world.occupancy().reserve(cell->coordinate,_entity);
    }
    explicit PlayerLocomotion(World& world,OccupancyRegistry::EntityId entity=1):
        spk::Behaviour3D("Player locomotion"),_world(world),_entity(entity) {
        _movement=Services::EventCenter::RequestPlayerMovement.subscribe([this](const spk::Vector3& direction) {
            if(!isActive() || moving() || direction==spk::Vector3{}) return;
            const int dx=direction.x>.5f?1:(direction.x<-.5f?-1:0);
            const int dz=direction.z>.5f?1:(direction.z<-.5f?-1:0);
            _start=owner()->transform().position();
            const auto route=_world.route(_start,dx,dz,_entity);
            if(!route || !_world.occupancy().reserve(route->to,_entity)) {
                Services::EventCenter::PlayerMovementRejected.trigger(_start+direction);
                return;
            }
            _target=route->destination;
            _edgeHeight=route->edgeHeight;
            _movementState.start(route->from,route->to,Duration);
            Services::EventCenter::PlayerMovementStarted.trigger(_target);
        });
    }
};
}
