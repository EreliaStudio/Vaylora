#pragma once
#include "voxel/shape.hpp"
#include <array>
#include <cmath>
#include <optional>

namespace vlr
{
	struct Cardinal4
	{
		// Clockwise: north, east, south, west. The center is stored separately.
		inline static constexpr std::array<std::array<int, 2>, 4> Directions{{{{0, -1}}, {{1, 0}}, {{0, 1}}, {{-1, 0}}}};
		static constexpr std::size_t opposite(std::size_t direction) noexcept
		{
			return (direction + Directions.size() / 2) % Directions.size();
		}
		std::array<std::optional<float>, 4> edges{};
		std::optional<float> center;
	};

	class Shape
	{
	public:
		using Horizontal = spk::Voxel::Shape::HorizontalOrientation;
		using Vertical = spk::Voxel::Shape::VerticalOrientation;
		struct Surfaces
		{
			Cardinal4 top;
			Cardinal4 bottom;
		};

	private:
		std::array<Surfaces, 8> _cache{};
		static std::size_t index(Horizontal h, Vertical v)
		{
			const auto angle = static_cast<unsigned>(h);
			return (angle / 90u) % 4u + (v == Vertical::YNegative ? 4u : 0u);
		}
		static void sample(const spk::Voxel::Shape::Polygon &polygon, float x, float z, std::optional<float> &value, bool top)
		{
			if (polygon.vertices.size() != 3)
			{
				return;
			}
			const auto &a = polygon.vertices[0].position;
			const auto &b = polygon.vertices[1].position;
			const auto &c = polygon.vertices[2].position;
			const float determinant = (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z);
			constexpr float epsilon = 0.00001f;
			if (std::abs(determinant) < epsilon)
			{
				return;
			}
			const float u = ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / determinant;
			const float v = ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / determinant;
			const float w = 1.f - u - v;
			if (u < -epsilon || v < -epsilon || w < -epsilon)
			{
				return;
			}
			const float y = u * a.y + v * b.y + w * c.y;
			if (!value || (top ? y > *value : y < *value))
			{
				value = y;
			}
		}
		static Cardinal4 calculate(const spk::Voxel::Shape::Instance &instance, bool top)
		{
			Cardinal4 result;
			for (const auto &polygon : instance.triangles())
			{
				if (top ? polygon.geometricNormal.y <= 0.00001f : polygon.geometricNormal.y >= -0.00001f)
				{
					continue;
				}
				sample(polygon, .5f, .5f, result.center, top);
				for (std::size_t i = 0; i < Cardinal4::Directions.size(); ++i)
				{
					const auto &d = Cardinal4::Directions[i];
					sample(polygon, .5f + .5f * d[0], .5f + .5f * d[1], result.edges[i], top);
				}
			}
			return result;
		}

	public:
		explicit Shape(const spk::Voxel::Shape &shape)
		{
			for (auto h : {Horizontal::XPositive, Horizontal::XNegative, Horizontal::ZPositive, Horizontal::ZNegative})
			{
				for (auto v : {Vertical::YPositive, Vertical::YNegative})
				{
					const auto &instance = shape.instance({h, v});
					_cache[index(h, v)] = {calculate(instance, true), calculate(instance, false)};
				}
			}
		}
		[[nodiscard]] const Surfaces &surfaces(Horizontal h, Vertical v) const noexcept
		{
			return _cache[index(h, v)];
		}
	};
}
