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
		BodyComponent() :
			spk::Component3D("Body component"),
			_entity("Body"),
			_renderer(_entity.addComponent<spk::ColorMesh3DRenderer>())
		{
			_entity.activate();
			_renderer.activate();
		}
		void attach(spk::Entity *entity) override
		{
			spk::Component3D::attach(entity);
			if (owner() != nullptr)
			{
				_entity.setParent(*owner());
			}
			else
			{
				_entity.clearParent();
			}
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
	};
}
