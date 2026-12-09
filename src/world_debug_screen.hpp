#pragma once
#include <chrono>
#include <format>
#include "debug_screen.hpp"
#include "services/event_center.hpp"
#include "engine/transform3d.hpp"
#include "engine/physics_component3d.hpp"
#include "core/context/update_context.hpp"
namespace vlr {
class WorldDebugScreen final : public DebugScreen {
    spk::ContractProvider<>::Contract _toggle;
    spk::Transform3D& _transform;
    spk::PhysicsComponent3D& _physics;
    spk::Transform3D::OnEditionContract _transformContract;
    spk::ContractProvider<const spk::Collider*>::Contract _grounded, _ungrounded;
    std::chrono::steady_clock::time_point _last{};
    std::size_t _renders=0, _updates=0;
    void vector(unsigned column,unsigned row,const char* name,const spk::Vector3& v) {
        setEntry(column,row,std::format("{} X: {:.2f}",name,v.x));
        setEntry(column,row+1,std::format("{} Y: {:.2f}",name,v.y));
        setEntry(column,row+2,std::format("{} Z: {:.2f}",name,v.z));
    }
    void pose() {
        vector(0,1,"Pos",_transform.position());
        vector(0,4,"Rot",_transform.eulerRotation());
        vector(0,7,"Scale",_transform.scale());
    }
    void grounding() { setEntry(1,1,_physics.isGrounded()?"Grounded: yes":"Grounded: no"); }
protected:
    void _updateState(spk::UpdateContext& context,spk::DeviceContext&) override {
        vector(1,2,"Vel",_physics.velocity());
        const auto now=std::chrono::steady_clock::now();
        if (now-_last<std::chrono::seconds(1)) return;
        const auto render=context.profiler.timeMeasurement(spk::Profiler::RenderFrameMeasurement).summary();
        const auto update=context.profiler.timeMeasurement(spk::Profiler::UpdateFrameMeasurement).summary();
        const auto elapsed=std::chrono::duration<double>(now-_last).count();
        if (_last.time_since_epoch().count()!=0 && render.nbSample>=_renders && update.nbSample>=_updates) {
            setEntry(2,1,std::format("FPS: {:.1f}",(render.nbSample-_renders)/elapsed));
            setEntry(2,2,std::format("UPS: {:.1f}",(update.nbSample-_updates)/elapsed));
        }
        _last=now; _renders=render.nbSample; _updates=update.nbSample;
        setEntry(2,3,std::format("Render avg: {:.2f} ms",std::chrono::duration<double,std::milli>(render.average).count()));
        setEntry(2,4,std::format("Update avg: {:.2f} ms",std::chrono::duration<double,std::milli>(update.average).count()));
    }
public:
    WorldDebugScreen(spk::Widget* parent,spk::Transform3D& transform,spk::PhysicsComponent3D& physics)
        : DebugScreen(parent),_transform(transform),_physics(physics) {
        _toggle=Services::EventCenter::ToggleDebugMode.subscribe([this]{toggleVisibility();});
        _transformContract=transform.subscribeToEdition([this](const spk::Transform3D&){if(isActive()) pose();});
        _grounded=physics.grounded().OnGrounded().subscribe([this](const spk::Collider*){if(isActive()) grounding();});
        _ungrounded=physics.grounded().OnUngrounded().subscribe([this](const spk::Collider*){if(isActive()) grounding();});
        setEntry(0,0,"PLAYER"); setEntry(1,0,"PHYSICS"); setEntry(2,0,"ENGINE"); setEntry(3,0,"WORLD"); setEntry(4,0,"RENDER");
        setEntry(3,1,"Chunks: N/A"); setEntry(4,1,"Triangles: N/A"); setEntry(4,2,"Draw calls: N/A");
    }
    void toggleVisibility() {
        toggle();
        if(isActive()) {
            pose(); grounding(); _last={};
            setEntry(2,1,"FPS: measuring"); setEntry(2,2,"UPS: measuring");
        }
    }
};
}
