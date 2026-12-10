#pragma once
#include "engine/component3d.hpp"
#include "rendering/engine/color_mesh_3d_renderer.hpp"

namespace vlr
{
	class BodyComponent final : public spk::Component3D
	{
		spk::Entity3D _entity;
		spk::ColorMesh3DRenderer &_renderer;

	public:
		explicit BodyComponent(spk::Entity3D &parent) :
			spk::Component3D("Body component"),
			_entity("Body", &parent),
			_renderer(_entity.addComponent<spk::ColorMesh3DRenderer>())
		{
			_entity.activate();
			_renderer.activate();
		}
		[[nodiscard]] spk::Entity3D &entity() noexcept
		{
			return _entity;
		}
		[[nodiscard]] const spk::Entity3D &entity() const noexcept
		{
			return _entity;
		}
		void bind(const spk::Mesh3D &mesh)
		{
			_renderer.bind(mesh);
		}
		void setColor(const spk::RGB &color)
		{
			_renderer.setColor(color);
		}
		void setVisible(bool visible)
		{
			if (visible)
			{
				_entity.activate();
			}
			else
			{
				_entity.deactivate();
			}
		}
		[[nodiscard]] bool visible() const noexcept
		{
			return _entity.isActive();
		}
	};
}
