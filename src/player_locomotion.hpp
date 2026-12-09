#pragma once
#include "engine/behaviour3d.hpp"
#include "engine/physics_component3d.hpp"
#include "services/event_center.hpp"
namespace vlr {
class PlayerLocomotion final : public spk::Behaviour3D {
    spk::Vector3 _direction{};
    bool _jump=false;
    spk::ContractProvider<const spk::Vector3&>::Contract _movement;
    spk::ContractProvider<>::Contract _jumpContract;
protected:
    void _updateState(spk::UpdateContext&) override {
        auto* physics=owner()->getComponent<spk::PhysicsComponent3D>();
        if(!physics) return;
        auto velocity=_direction*spk::Vector3{4,4,4};
        velocity.y=physics->isGrounded()?(_jump?5.f:0.f):physics->velocity().y;
        _jump=false;
        physics->setVelocity(velocity);
    }
public:
    PlayerLocomotion():spk::Behaviour3D("Player locomotion") {
        _movement=Services::EventCenter::RequestPlayerMovement.subscribe([this](const spk::Vector3& d){if(isActive()) _direction=d;});
        _jumpContract=Services::EventCenter::RequestPlayerJump.subscribe([this]{if(isActive()) _jump=true;});
    }
};
}
