#pragma once
#include <algorithm>
#include <chrono>
#include <cmath>
#include "engine/behaviour3d.hpp"
#include "core/context/update_context.hpp"
#include "world/world.hpp"
#include "services/event_center.hpp"

namespace vlr {
class PlayerLocomotion final : public spk::Behaviour3D {
    const World& _world;
    spk::Vector3 _start{}, _target{};
    float _progress=1.f;
    static constexpr float Duration=.25f;
    spk::ContractProvider<const spk::Vector3&>::Contract _movement;
protected:
    void _updateState(spk::UpdateContext& context) override {
        if(_progress>=1.f) return;
        _progress=std::min(1.f,_progress+std::chrono::duration<float>(context.deltaTime).count()/Duration);
        const float t=_progress*_progress*(3.f-2.f*_progress);
        owner()->transform().place(_start+spk::Vector3{(_target.x-_start.x)*t,(_target.y-_start.y)*t,(_target.z-_start.z)*t});
        if(_progress>=1.f) Services::EventCenter::PlayerMovementFinished.trigger(_target);
    }
public:
    void reset() noexcept { _progress=1.f; }
    explicit PlayerLocomotion(const World& world):spk::Behaviour3D("Player locomotion"),_world(world) {
        _movement=Services::EventCenter::RequestPlayerMovement.subscribe([this](const spk::Vector3& direction) {
            if(!isActive() || _progress<1.f || direction==spk::Vector3{}) return;
            const int dx=direction.x>.5f?1:(direction.x<-.5f?-1:0);
            const int dz=direction.z>.5f?1:(direction.z<-.5f?-1:0);
            _start=owner()->transform().position();
            const auto destination=_world.destination(_start,dx,dz);
            if(!destination) {
                Services::EventCenter::PlayerMovementRejected.trigger(_start+direction);
                return;
            }
            _target=*destination;
            _progress=0.f;
            Services::EventCenter::PlayerMovementStarted.trigger(_target);
        });
    }
};
}
