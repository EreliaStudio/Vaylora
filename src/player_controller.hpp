#pragma once
#include "engine/physics_component3d.hpp"
#include "input/keyboard.hpp"
namespace vaylora {
class PlayerController {
public:
    void update(spk::PhysicsComponent3D &physics, const spk::Keyboard &keyboard, bool jump) const {
        using namespace spk;
        const auto pressed = [&](Keyboard::Key key) { return keyboard[key] == InputState::Down ? 1.f : 0.f; };
        Vector3 direction{pressed(Keyboard::D)-pressed(Keyboard::Q),0,pressed(Keyboard::S)-pressed(Keyboard::Z)};
        if (direction != Vector3{}) direction=direction.normalized()*Vector3{4,4,4};
        direction.y=physics.isGrounded() ? (jump ? 5.f : 0.f) : physics.velocity().y;
        physics.setVelocity(direction);
    }
};
}
