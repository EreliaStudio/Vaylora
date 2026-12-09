#pragma once
#include "engine/behaviour3d.hpp"
#include "engine/physics_component3d.hpp"
#include "input/device_context.hpp"

namespace vaylora
{
    class PlayerController final : public spk::Behaviour3D
    {
        spk::Vector3 _direction{};
        bool _previousSpace = false;
        bool _jumpPending = false;
        static constexpr float WalkSpeed = 4.0f;
        static constexpr float JumpSpeed = 5.0f;

    protected:
        void _updateState(spk::UpdateContext &) override
        {
            auto *physics = owner()->getComponent<spk::PhysicsComponent3D>();
            if (!physics) return;
            auto velocity = _direction;
            velocity.y = physics->isGrounded() ? (_jumpPending ? JumpSpeed : 0.0f) : physics->velocity().y;
            _jumpPending = false;
            physics->setVelocity(velocity);
        }

    public:
        PlayerController() : spk::Behaviour3D("Player controller") {}

        void sampleInput(const spk::Keyboard &keyboard)
        {
            using namespace spk;
            const auto pressed = [&](Keyboard::Key key) {
                return keyboard[key] == InputState::Down ? 1.0f : 0.0f;
            };
            _direction = {pressed(Keyboard::D)-pressed(Keyboard::Q), 0, pressed(Keyboard::S)-pressed(Keyboard::Z)};
            if (_direction != Vector3{})
                _direction = _direction.normalized() * Vector3{WalkSpeed, WalkSpeed, WalkSpeed};
            const bool space = pressed(Keyboard::Space) != 0;
            _jumpPending = _jumpPending || (space && !_previousSpace);
            _previousSpace = space;
        }
    };
}
