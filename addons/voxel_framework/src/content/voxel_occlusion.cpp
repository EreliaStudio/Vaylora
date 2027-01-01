#include "voxel_occlusion.hpp"

#include <algorithm>
#include <cmath>
#include <cstring>
#include <iterator>
#include <mutex>
#include <utility>

namespace vx
{
	namespace
	{
		[[nodiscard]] Vector2 project_point(const Vector3 &point, int direction) noexcept
		{
			switch (direction / 2)
			{
			case 0:
				return {point.y, point.z};
			case 1:
				return {point.x, point.z};
			default:
				return {point.x, point.y};
			}
		}

		[[nodiscard]] float cross_2d(const Vector2 &a, const Vector2 &b, const Vector2 &c) noexcept
		{
			return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x);
		}

		[[nodiscard]] float projected_area(const std::vector<MeshVertex> &vertices, int direction) noexcept
		{
			float result = 0.0f;
			const std::size_t count = vertices.size();
			for (std::size_t i = 0; i < count; ++i)
			{
				const Vector2 a = project_point(vertices[i].position, direction);
				const Vector2 b = project_point(vertices[(i + 1) % count].position, direction);
				result += a.x * b.y - a.y * b.x;
			}
			return result * 0.5f;
		}

		[[nodiscard]] MeshVertex interpolate_vertex(const MeshVertex &a, const MeshVertex &b, float t) noexcept
		{
			MeshVertex vertex;
			vertex.position = a.position + (b.position - a.position) * t;
			vertex.uv = a.uv + (b.uv - a.uv) * t;
			vertex.normal = a.normal;
			const Vector3 normal = a.normal + (b.normal - a.normal) * t;
			if (normal.length_squared() > 1.0e-12f)
			{
				vertex.normal = normal.normalized();
			}
			vertex.flipbook = a.flipbook;
			return vertex;
		}

		struct PolygonPartition
		{
			std::vector<MeshVertex> outside;
			std::vector<MeshVertex> inside;
		};

		[[nodiscard]] PolygonPartition split_polygon(
			const std::vector<MeshVertex> &input,
			const Vector2 &a,
			const Vector2 &b,
			int direction,
			float sign,
			float tolerance)
		{
			PolygonPartition result;
			if (input.empty())
			{
				return result;
			}
			result.outside.reserve(input.size() + 1);
			result.inside.reserve(input.size() + 1);
			const auto distance = [&](const MeshVertex &vertex) {
				const float value = sign * cross_2d(a, b, project_point(vertex.position, direction));
				return std::abs(value) <= tolerance ? 0.0f : value;
			};
			const float first_distance = distance(input.front());
			float dp = first_distance;
			for (std::size_t i = 0; i < input.size(); ++i)
			{
				const MeshVertex &p = input[i];
				const MeshVertex &q = input[(i + 1) % input.size()];
				const float dq = i + 1 < input.size() ? distance(q) : first_distance;
				const bool p_inside = dp >= 0.0f;
				const bool q_inside = dq >= 0.0f;
				if (p_inside)
				{
					result.inside.push_back(p);
				}
				else
				{
					result.outside.push_back(p);
				}
				if (p_inside != q_inside && std::abs(dp - dq) > kOcclusionClipDenominatorTolerance)
				{
					const float t = std::clamp(dp / (dp - dq), 0.0f, 1.0f);
					const MeshVertex intersection = interpolate_vertex(p, q, t);
					result.inside.push_back(intersection);
					result.outside.push_back(intersection);
				}
				dp = dq;
			}
			return result;
		}

		struct ProjectedOccluder
		{
			std::vector<Vector2> vertices;
			float winding = 1.0f;
		};

		[[nodiscard]] ProjectedOccluder project_occluder(const ShapePolygon &polygon, int direction)
		{
			ProjectedOccluder result;
			result.vertices.reserve(polygon.vertices.size());
			for (const MeshVertex &vertex : polygon.vertices)
			{
				result.vertices.push_back(project_point(vertex.position, direction));
			}
			result.winding = projected_area(polygon.vertices, direction) >= 0.0f ? 1.0f : -1.0f;
			return result;
		}

		[[nodiscard]] std::vector<ShapePolygon> subtract_occluder(
			const ShapePolygon &source,
			const ProjectedOccluder &blocker,
			int direction,
			float tolerance)
		{
			std::vector<ShapePolygon> visible;
			visible.reserve(blocker.vertices.size());
			std::vector<MeshVertex> remainder = source.vertices;
			for (std::size_t i = 0; i < blocker.vertices.size() && remainder.size() >= 3; ++i)
			{
				const Vector2 &a = blocker.vertices[i];
				const Vector2 &b = blocker.vertices[(i + 1) % blocker.vertices.size()];
				PolygonPartition pieces = split_polygon(remainder, a, b, direction, blocker.winding, tolerance);
				if (pieces.outside.size() >= 3 && std::abs(projected_area(pieces.outside, direction)) > tolerance * tolerance)
				{
					ShapePolygon fragment;
					fragment.normal = source.normal;
					fragment.boundary = source.boundary;
					fragment.vertices = std::move(pieces.outside);
					visible.push_back(std::move(fragment));
				}
				remainder = std::move(pieces.inside);
			}
			return visible;
		}

		[[nodiscard]] ShapePolygon unit_face_polygon(int direction)
		{
			const int axis = direction / 2;
			const float plane = (direction & 1) == 0 ? 1.0f : 0.0f;
			const int u = axis == 0 ? 1 : 0;
			const int v = axis == 2 ? 1 : 2;
			static constexpr float coords[4][2] = {{0.0f, 0.0f}, {1.0f, 0.0f}, {1.0f, 1.0f}, {0.0f, 1.0f}};
			ShapePolygon polygon;
			polygon.boundary = direction;
			polygon.normal = direction_info(direction).normal;
			polygon.vertices.reserve(4);
			for (int corner = 0; corner < 4; ++corner)
			{
				MeshVertex vertex;
				float p[3] = {0.0f, 0.0f, 0.0f};
				p[axis] = plane;
				p[u] = coords[corner][0];
				p[v] = coords[corner][1];
				vertex.position = {p[0], p[1], p[2]};
				vertex.normal = polygon.normal;
				vertex.uv = {coords[corner][0], coords[corner][1]};
				polygon.vertices.push_back(vertex);
			}
			return polygon;
		}
	}

	std::vector<ShapePolygon> clip_boundary_polygons(
		const std::vector<ShapePolygon> &source,
		const std::vector<ShapePolygon> &blocker_outer,
		int direction,
		float tolerance)
	{
		std::vector<ShapePolygon> fragments;
		if (source.empty() || blocker_outer.empty())
		{
			fragments = source;
			return fragments;
		}
		const Vector3 translation = direction_info(direction).normal;
		std::vector<ProjectedOccluder> occluders;
		occluders.reserve(blocker_outer.size());
		for (const ShapePolygon &occluder : blocker_outer)
		{
			if (occluder.vertices.size() < 3)
			{
				continue;
			}
			// Only surfaces facing the source cell can hide it.
			if (occluder.normal.dot(translation) >= 0.0f)
			{
				continue;
			}
			occluders.push_back(project_occluder(occluder, direction));
		}
		if (occluders.empty())
		{
			fragments = source;
			return fragments;
		}
		for (const ShapePolygon &polygon : source)
		{
			if (polygon.vertices.size() < 3)
			{
				continue;
			}
			std::vector<ShapePolygon> current{polygon};
			for (const ProjectedOccluder &occluder : occluders)
			{
				std::vector<ShapePolygon> next;
				next.reserve(current.size() + 1);
				for (const ShapePolygon &fragment : current)
				{
					auto pieces = subtract_occluder(fragment, occluder, direction, tolerance);
					next.insert(next.end(), std::make_move_iterator(pieces.begin()), std::make_move_iterator(pieces.end()));
				}
				current = std::move(next);
				if (current.empty())
				{
					break;
				}
			}
			fragments.insert(fragments.end(), std::make_move_iterator(current.begin()), std::make_move_iterator(current.end()));
		}
		return fragments;
	}

	OcclusionResult compute_occlusion(
		const OrientedShape &source,
		const OrientedShape &blocker,
		int direction,
		float tolerance)
	{
		OcclusionResult result;
		const auto &source_outer = source.outer[static_cast<std::size_t>(direction)];
		if (source_outer.empty())
		{
			return result;
		}
		const std::vector<ShapePolygon> fragments = clip_boundary_polygons(
			source_outer,
			blocker.outer[static_cast<std::size_t>(opposite_dir(direction))],
			direction,
			tolerance);
		std::size_t triangle_count = 0;
		for (const ShapePolygon &fragment : fragments)
		{
			if (fragment.vertices.size() >= 3)
			{
				triangle_count += fragment.vertices.size() - 2;
			}
		}
		result.triangles.reserve(triangle_count);
		const float area_threshold = 2.0f * tolerance * tolerance;
		for (const ShapePolygon &fragment : fragments)
		{
			const auto &vertices = fragment.vertices;
			for (std::size_t i = 1; i + 1 < vertices.size(); ++i)
			{
				const MeshVertex &a = vertices[0];
				const MeshVertex &b = vertices[i + 1];
				const MeshVertex &c = vertices[i];
				const Vector3 ab = b.position - a.position;
				const Vector3 ac = c.position - a.position;
				if (ab.cross(ac).length() <= area_threshold)
				{
					continue;
				}
				result.triangles.push_back({a, b, c});
			}
		}
		return result;
	}

	bool blocker_fully_occludes(
		const OrientedShape &blocker,
		int direction,
		float tolerance)
	{
		const auto &opposing = blocker.outer[static_cast<std::size_t>(opposite_dir(direction))];
		if (opposing.empty())
		{
			return false;
		}
		if (blocker.is_full_cube)
		{
			return true;
		}
		const std::vector<ShapePolygon> unit_face{unit_face_polygon(direction)};
		const std::vector<ShapePolygon> fragments = clip_boundary_polygons(unit_face, opposing, direction, tolerance);
		return fragments.empty();
	}

	std::shared_ptr<const OcclusionResult> OcclusionCache::get(
		std::uint32_t source_index,
		std::uint8_t source_orientation,
		const OrientedShape &source,
		std::uint32_t blocker_index,
		std::uint8_t blocker_orientation,
		const OrientedShape &blocker,
		int direction,
		float tolerance)
	{
		std::uint32_t tolerance_bits = 0;
		std::memcpy(&tolerance_bits, &tolerance, sizeof(float));
		const Key key{occlusion_cache_key(
						  source_index,
						  source_orientation,
						  blocker_index,
						  blocker_orientation,
						  direction),
					  tolerance_bits};
		{
			const std::shared_lock<std::shared_mutex> lock(_mutex);
			const auto it = _entries.find(key);
			if (it != _entries.end())
			{
				_hits.fetch_add(1, std::memory_order_relaxed);
				return it->second;
			}
		}
		_misses.fetch_add(1, std::memory_order_relaxed);
		auto computed = std::make_shared<OcclusionResult>(compute_occlusion(source, blocker, direction, tolerance));
		const std::unique_lock<std::shared_mutex> lock(_mutex);
		const auto [it, inserted] = _entries.try_emplace(key, std::move(computed));
		return it->second;
	}

	void OcclusionCache::clear()
	{
		const std::unique_lock<std::shared_mutex> lock(_mutex);
		_entries.clear();
		_hits.store(0, std::memory_order_relaxed);
		_misses.store(0, std::memory_order_relaxed);
	}

	std::size_t OcclusionCache::entry_count() const
	{
		const std::shared_lock<std::shared_mutex> lock(_mutex);
		return _entries.size();
	}

	std::uint64_t OcclusionCache::hits() const noexcept
	{
		return _hits.load(std::memory_order_relaxed);
	}

	std::uint64_t OcclusionCache::misses() const noexcept
	{
		return _misses.load(std::memory_order_relaxed);
	}
}
