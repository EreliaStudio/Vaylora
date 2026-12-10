#pragma once
#include "engine/component3d.hpp"
#include "rendering/engine/color_mesh_3d_renderer.hpp"

namespace vlr
{
	class BodyComponent final : public spk::Component3D
	{
		spk::ColorMesh3DRenderer &_renderer;

	public:
		explicit BodyComponent(spk::Entity3D &body) :
			spk::Component3D("Body component"),
			_renderer(body.addComponent<spk::ColorMesh3DRenderer>())
		{
			_renderer.activate();
		}
		[[nodiscard]] spk::Entity3D &entity() noexcept
		{
			return *owner();
		}
		[[nodiscard]] const spk::Entity3D &entity() const noexcept
		{
			return *owner();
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
				entity().activate();
			}
			else
			{
				entity().deactivate();
			}
		}
		[[nodiscard]] bool visible() const noexcept
		{
			return entity().isActive();
		}
	};
}
