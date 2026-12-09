#pragma once
#include "engine/behaviour3d.hpp"
#include "services/action_mapper.hpp"
#include "services/event_center.hpp"
namespace vlr {
class PlayerController final : public spk::Behaviour3D {
    bool _previousJump=false;
public:
    PlayerController():spk::Behaviour3D("Player controller") {}
    void sampleInput(const spk::DeviceContext& d) {
        if(!isActive()) return;
        const auto v=[&](const char* n){return Services::ActionMapper.control(n).matches(d)?1.f:0.f;};
        spk::Vector3 direction{v("MoveRight")-v("MoveLeft"),0,v("MoveBack")-v("MoveForward")};
        if(direction!=spk::Vector3{}) direction=direction.normalized();
        Services::EventCenter::RequestPlayerMovement.trigger(direction);
        const bool jump=v("Jump")!=0;
        if(jump&&!_previousJump) Services::EventCenter::RequestPlayerJump.trigger();
        _previousJump=jump;
    }
};
}
