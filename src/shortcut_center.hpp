#pragma once
#include <functional>
#include <map>
#include "input/device_context.hpp"
#include "ui/widget.hpp"
namespace vaylora {
class ShortcutCenter final : public spk::Widget {
    struct Binding { std::function<void()> action; bool down = false; };
    std::map<spk::Keyboard::Key, Binding> _bindings;
protected:
    void _updateState(spk::UpdateContext&, spk::DeviceContext& device) override {
        for (auto& [key, binding] : _bindings) {
            const bool down = device.keyboard[key] == spk::InputState::Down;
            const bool trigger = down && !binding.down;
            binding.down = down;
            if (trigger) binding.action();
        }
    }
public:
    explicit ShortcutCenter(spk::Widget* parent) : Widget("Shortcut center", parent) { activate(); }
    void bind(spk::Keyboard::Key key, std::function<void()> action) {
        _bindings.insert_or_assign(key, Binding{std::move(action)});
    }
};
}
