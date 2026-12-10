#pragma once
#include <cmath>
#include <numbers>
#include "engine/behaviour3d.hpp"
#include "services/action_mapper.hpp"
#include "services/event_center.hpp"
namespace vlr {
class PlayerController final : public spk::Behaviour3D {
    bool _previousJump=false;
public:
    PlayerController():spk::Behaviour3D("Player controller") {}
    void sampleInput(const spk::DeviceContext& d,float cameraYaw=0.f) {
        if(!isActive()) return;
        const auto v=[&](const char* n){return Services::ActionMapper.control(n).matches(d)?1.f:0.f;};
        spk::Vector3 direction{v("MoveRight")-v("MoveLeft"),0,v("MoveBack")-v("MoveForward")};
        if(direction!=spk::Vector3{}) {
            // Keep grid requests cardinal and rotate relative to the nearest camera quadrant.
            if(direction.x!=0.f && direction.z!=0.f) direction.z=0.f;
            const auto angle=std::round(cameraYaw/(std::numbers::pi_v<float>/2.f))*(std::numbers::pi_v<float>/2.f);
            const float x=direction.x,z=direction.z;
            direction={std::round(x*std::cos(angle)+z*std::sin(angle)),0,
                       std::round(-x*std::sin(angle)+z*std::cos(angle))};
        }
        Services::EventCenter::RequestPlayerMovement.trigger(direction);
        const bool jump=v("Jump")!=0;
        if(jump&&!_previousJump) Services::EventCenter::RequestPlayerJump.trigger();
        _previousJump=jump;
    }
};
}
