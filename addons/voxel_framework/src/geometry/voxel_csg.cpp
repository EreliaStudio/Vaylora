#include "voxel_csg.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>
#include <map>
#include <memory>
#include <numeric>
#include <tuple>
#include <utility>

namespace vx
{
	namespace
	{
		constexpr float SplitEpsilon = 1.0e-5f;

		enum VertexType : int
		{
			Coplanar = 0,
			Front = 1,
			Back = 2,
			Spanning = 3
		};

		enum PolygonType : int
		{
			PolyCoplanar = 0,
			PolyFront = 1,
			PolyBack = 2,
			PolySpanning = 3
		};

		[[nodiscard]] CsgPlane plane_from_vertices(const std::vector<CsgVertex> &vertices)
		{
			CsgPlane plane;
			plane.normal = csg_polygon_normal(vertices);
			plane.w = plane.normal.dot(vertices[0].position);
			return plane;
		}

		void flip_polygon(CsgPolygon &polygon)
		{
			std::reverse(polygon.vertices.begin(), polygon.vertices.end());
			polygon.plane.flip();
		}

		void split_polygon(
			const CsgPlane &plane,
			const CsgPolygon &polygon,
			std::vector<CsgPolygon> &coplanar_front,
			std::vector<CsgPolygon> &coplanar_back,
			std::vector<CsgPolygon> &front,
			std::vector<CsgPolygon> &back)
		{
			std::vector<int> types;
			types.reserve(polygon.vertices.size());
			int polygon_type = PolyCoplanar;
			for (const CsgVertex &vertex : polygon.vertices)
			{
				const float distance = plane.distance(vertex.position);
				const int type = distance < -SplitEpsilon ? Back : (distance > SplitEpsilon ? Front : Coplanar);
				polygon_type |= type;
				types.push_back(type);
			}
			switch (polygon_type)
			{
			case PolyCoplanar:
				if (plane.normal.dot(polygon.plane.normal) > 0.0f)
				{
					coplanar_front.push_back(polygon);
				}
				else
				{
					coplanar_back.push_back(polygon);
				}
				break;
			case PolyFront:
				front.push_back(polygon);
				break;
			case PolyBack:
				back.push_back(polygon);
				break;
			default:
			{
				std::vector<CsgVertex> front_vertices;
				std::vector<CsgVertex> back_vertices;
				const std::size_t count = polygon.vertices.size();
				for (std::size_t i = 0; i < count; ++i)
				{
					const std::size_t j = (i + 1) % count;
					const int ti = types[i];
					const int tj = types[j];
					const CsgVertex &vi = polygon.vertices[i];
					const CsgVertex &vj = polygon.vertices[j];
					if (ti != Back)
					{
						front_vertices.push_back(vi);
					}
					if (ti != Front)
					{
						back_vertices.push_back(vi);
					}
					if ((ti | tj) == Spanning)
					{
						const float denominator = plane.normal.dot(vj.position - vi.position);
						const float t = std::abs(denominator) > 1.0e-12f ? (plane.w - plane.normal.dot(vi.position)) / denominator : 0.0f;
						CsgVertex split;
						split.position = vi.position + (vj.position - vi.position) * t;
						split.uv = vi.uv + (vj.uv - vi.uv) * t;
						front_vertices.push_back(split);
						back_vertices.push_back(split);
					}
				}
				if (front_vertices.size() >= 3)
				{
					CsgPolygon piece = polygon;
					piece.vertices = std::move(front_vertices);
					front.push_back(std::move(piece));
				}
				if (back_vertices.size() >= 3)
				{
					CsgPolygon piece = polygon;
					piece.vertices = std::move(back_vertices);
					back.push_back(std::move(piece));
				}
				break;
			}
			}
		}

		struct BspNode
		{
			bool has_plane = false;
			CsgPlane plane{};
			std::vector<CsgPolygon> polygons;
			std::unique_ptr<BspNode> front;
			std::unique_ptr<BspNode> back;

			void build(const std::vector<CsgPolygon> &input)
			{
				if (input.empty())
				{
					return;
				}
				if (!has_plane)
				{
					plane = input.front().plane;
					has_plane = true;
				}
				std::vector<CsgPolygon> front_polys;
				std::vector<CsgPolygon> back_polys;
				for (const CsgPolygon &polygon : input)
				{
					split_polygon(plane, polygon, polygons, polygons, front_polys, back_polys);
				}
				if (!front_polys.empty())
				{
					if (front == nullptr)
					{
						front = std::make_unique<BspNode>();
					}
					front->build(front_polys);
				}
				if (!back_polys.empty())
				{
					if (back == nullptr)
					{
						back = std::make_unique<BspNode>();
					}
					back->build(back_polys);
				}
			}

			void invert()
			{
				for (CsgPolygon &polygon : polygons)
				{
					flip_polygon(polygon);
				}
				if (has_plane)
				{
					plane.flip();
				}
				std::swap(front, back);
				if (front != nullptr)
				{
					front->invert();
				}
				if (back != nullptr)
				{
					back->invert();
				}
			}

			[[nodiscard]] std::vector<CsgPolygon> clip_polygons(const std::vector<CsgPolygon> &input) const
			{
				if (!has_plane)
				{
					return input;
				}
				std::vector<CsgPolygon> front_polys;
				std::vector<CsgPolygon> back_polys;
				for (const CsgPolygon &polygon : input)
				{
					split_polygon(plane, polygon, front_polys, back_polys, front_polys, back_polys);
				}
				std::vector<CsgPolygon> result = front != nullptr ? front->clip_polygons(front_polys) : std::move(front_polys);
				if (back != nullptr)
				{
					std::vector<CsgPolygon> kept_back = back->clip_polygons(back_polys);
					result.insert(result.end(), kept_back.begin(), kept_back.end());
				}
				return result;
			}

			void clip_to(const BspNode &other)
			{
				polygons = other.clip_polygons(polygons);
				if (front != nullptr)
				{
					front->clip_to(other);
				}
				if (back != nullptr)
				{
					back->clip_to(other);
				}
			}

			[[nodiscard]] std::vector<CsgPolygon> all_polygons() const
			{
				std::vector<CsgPolygon> result = polygons;
				if (front != nullptr)
				{
					std::vector<CsgPolygon> front_polys = front->all_polygons();
					result.insert(result.end(), front_polys.begin(), front_polys.end());
				}
				if (back != nullptr)
				{
					std::vector<CsgPolygon> back_polys = back->all_polygons();
					result.insert(result.end(), back_polys.begin(), back_polys.end());
				}
				return result;
			}
		};

		struct DisjointSet
		{
			std::vector<int> parent;

			explicit DisjointSet(int count) :
				parent(static_cast<std::size_t>(count))
			{
				std::iota(parent.begin(), parent.end(), 0);
			}

			int find(int value)
			{
				while (parent[static_cast<std::size_t>(value)] != value)
				{
					parent[static_cast<std::size_t>(value)] = parent[static_cast<std::size_t>(parent[static_cast<std::size_t>(value)])];
					value = parent[static_cast<std::size_t>(value)];
				}
				return value;
			}

			void unite(int a, int b)
			{
				a = find(a);
				b = find(b);
				if (a != b)
				{
					parent[static_cast<std::size_t>(a)] = b;
				}
			}
		};
	}

	Vector3 csg_polygon_normal(const std::vector<CsgVertex> &vertices)
	{
		Vector3 normal{};
		const std::size_t count = vertices.size();
		if (count < 3)
		{
			return {0, 1, 0};
		}
		for (std::size_t i = 0; i < count; ++i)
		{
			const Vector3 &a = vertices[i].position;
			const Vector3 &b = vertices[(i + 1) % count].position;
			normal.x += (a.y - b.y) * (a.z + b.z);
			normal.y += (a.z - b.z) * (a.x + b.x);
			normal.z += (a.x - b.x) * (a.y + b.y);
		}
		const float length = normal.length();
		return length > 1.0e-9f ? normal / length : Vector3{0, 1, 0};
	}

	float csg_polygon_area(const std::vector<CsgVertex> &vertices)
	{
		if (vertices.size() < 3)
		{
			return 0.0f;
		}
		float area = 0.0f;
		for (std::size_t i = 1; i + 1 < vertices.size(); ++i)
		{
			area += (vertices[i].position - vertices[0].position).cross(vertices[i + 1].position - vertices[0].position).length() * 0.5f;
		}
		return area;
	}

	std::vector<CsgPolygon> csg_make_box(const Vector3 &minimum, const Vector3 &maximum, const std::string &side_slot, const std::string &top_slot, const std::string &bottom_slot)
	{
		static const Vector3 corners[6][4] = {
			{{1, 0, 1}, {1, 0, 0}, {1, 1, 0}, {1, 1, 1}}, // +X
			{{0, 0, 0}, {0, 0, 1}, {0, 1, 1}, {0, 1, 0}}, // -X
			{{0, 1, 1}, {1, 1, 1}, {1, 1, 0}, {0, 1, 0}}, // +Y
			{{0, 0, 0}, {1, 0, 0}, {1, 0, 1}, {0, 0, 1}}, // -Y
			{{0, 0, 1}, {1, 0, 1}, {1, 1, 1}, {0, 1, 1}}, // +Z
			{{1, 0, 0}, {0, 0, 0}, {0, 1, 0}, {1, 1, 0}}, // -Z
		};
		static const Vector2 uvs[4] = {{0, 1}, {1, 1}, {1, 0}, {0, 0}};
		const std::string *slots[6] = {&side_slot, &side_slot, &top_slot, &bottom_slot, &side_slot, &side_slot};
		std::vector<CsgPolygon> polygons;
		polygons.reserve(6);
		for (int dir = 0; dir < 6; ++dir)
		{
			CsgPolygon polygon;
			polygon.slot = *slots[dir];
			for (int corner = 0; corner < 4; ++corner)
			{
				const Vector3 &c = corners[dir][corner];
				CsgVertex vertex;
				vertex.position = {c.x != 0.0f ? maximum.x : minimum.x, c.y != 0.0f ? maximum.y : minimum.y, c.z != 0.0f ? maximum.z : minimum.z};
				vertex.uv = uvs[corner];
				polygon.vertices.push_back(vertex);
			}
			polygon.plane = plane_from_vertices(polygon.vertices);
			polygons.push_back(std::move(polygon));
		}
		return polygons;
	}

	namespace
	{
		struct Profile2D
		{
			float x = 0.0f;
			float y = 0.0f;
		};

		float profile_cross2(const Profile2D &a, const Profile2D &b, const Profile2D &c)
		{
			return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x);
		}

		float profile_polygon_area2(const std::vector<Profile2D> &points)
		{
			float area = 0.0f;
			for (std::size_t i = 0; i < points.size(); ++i)
			{
				const Profile2D &a = points[i];
				const Profile2D &b = points[(i + 1) % points.size()];
				area += a.x * b.y - b.x * a.y;
			}
			return area * 0.5f;
		}

		bool profile_point_in_triangle(const Profile2D &a, const Profile2D &b, const Profile2D &c, const Profile2D &p)
		{
			const float d1 = profile_cross2(a, b, p);
			const float d2 = profile_cross2(b, c, p);
			const float d3 = profile_cross2(c, a, p);
			const float eps = 1.0e-6f;
			const bool has_neg = d1 < -eps || d2 < -eps || d3 < -eps;
			const bool has_pos = d1 > eps || d2 > eps || d3 > eps;
			return !(has_neg && has_pos);
		}

		bool profile_segments_intersect(const Profile2D &a, const Profile2D &b, const Profile2D &c, const Profile2D &d)
		{
			const float eps = 1.0e-6f;
			const float d1 = profile_cross2(a, b, c);
			const float d2 = profile_cross2(a, b, d);
			const float d3 = profile_cross2(c, d, a);
			const float d4 = profile_cross2(c, d, b);
			if (((d1 > eps && d2 < -eps) || (d1 < -eps && d2 > eps)) && ((d3 > eps && d4 < -eps) || (d3 < -eps && d4 > eps)))
			{
				return true;
			}
			const auto on_segment = [&](const Profile2D &p, const Profile2D &q, const Profile2D &r) {
				return std::abs(profile_cross2(p, q, r)) <= eps &&
					   r.x >= std::min(p.x, q.x) - eps && r.x <= std::max(p.x, q.x) + eps &&
					   r.y >= std::min(p.y, q.y) - eps && r.y <= std::max(p.y, q.y) + eps;
			};
			return on_segment(a, b, c) || on_segment(a, b, d) || on_segment(c, d, a) || on_segment(c, d, b);
		}

		bool profile_is_simple2(const std::vector<Profile2D> &points)
		{
			const std::size_t count = points.size();
			if (count < 3)
			{
				return false;
			}
			for (std::size_t i = 0; i < count; ++i)
			{
				const Profile2D &a = points[i];
				const Profile2D &b = points[(i + 1) % count];
				for (std::size_t j = i + 1; j < count; ++j)
				{
					const std::size_t j_next = (j + 1) % count;
					if (j == i || j_next == i || j == (i + 1) % count)
					{
						continue;
					}
					if (profile_segments_intersect(a, b, points[j], points[j_next]))
					{
						return false;
					}
				}
			}
			return true;
		}

		bool profile_ear_clip(const std::vector<Profile2D> &points, std::vector<std::array<int, 3>> &triangles)
		{
			triangles.clear();
			const int count = static_cast<int>(points.size());
			if (count < 3)
			{
				return false;
			}
			std::vector<int> remaining;
			remaining.reserve(static_cast<std::size_t>(count));
			for (int i = 0; i < count; ++i)
			{
				remaining.push_back(i);
			}
			int guard = 0;
			while (remaining.size() > 3 && guard < count * count)
			{
				++guard;
				bool clipped = false;
				const int n = static_cast<int>(remaining.size());
				for (int i = 0; i < n; ++i)
				{
					const int prev = remaining[(i + n - 1) % n];
					const int curr = remaining[i];
					const int next = remaining[(i + 1) % n];
					if (profile_cross2(points[prev], points[curr], points[next]) <= 1.0e-6f)
					{
						continue;
					}
					bool contains_other = false;
					for (int j = 0; j < n; ++j)
					{
						const int other = remaining[j];
						if (other == prev || other == curr || other == next)
						{
							continue;
						}
						if (profile_point_in_triangle(points[prev], points[curr], points[next], points[other]))
						{
							contains_other = true;
							break;
						}
					}
					if (contains_other)
					{
						continue;
					}
					triangles.push_back({prev, curr, next});
					remaining.erase(remaining.begin() + i);
					clipped = true;
					break;
				}
				if (!clipped)
				{
					return false;
				}
			}
			if (remaining.size() == 3)
			{
				const Profile2D &a = points[remaining[0]];
				const Profile2D &b = points[remaining[1]];
				const Profile2D &c = points[remaining[2]];
				if (std::abs(profile_cross2(a, b, c)) > 1.0e-7f)
				{
					triangles.push_back({remaining[0], remaining[1], remaining[2]});
				}
			}
			return !triangles.empty();
		}

		bool prepare_profile_data(
			const std::vector<Vector3> &raw,
			const Vector3 &normal,
			std::vector<Vector3> &clean3d,
			std::vector<Profile2D> &clean2d)
		{
			clean3d.clear();
			clean2d.clear();
			if (raw.size() < 3 || raw.size() > 64 || normal.length_squared() < 1.0e-8f)
			{
				return false;
			}
			const Vector3 n = normal.normalized();
			const Vector3 origin = raw[0];
			std::vector<Vector3> projected;
			projected.reserve(raw.size());
			for (const Vector3 &p : raw)
			{
				if (!std::isfinite(p.x) || !std::isfinite(p.y) || !std::isfinite(p.z))
				{
					return false;
				}
				const Vector3 on_plane = p - n * (p - origin).dot(n);
				if (!projected.empty() && (on_plane - projected.back()).length() < 1.0e-4f)
				{
					continue;
				}
				projected.push_back(on_plane);
			}
			if (projected.size() > 1 && (projected.front() - projected.back()).length() < 1.0e-4f)
			{
				projected.pop_back();
			}
			if (projected.size() < 3)
			{
				return false;
			}
			const Vector3 helper = std::abs(n.y) < 0.9f ? Vector3(0, 1, 0) : Vector3(1, 0, 0);
			const Vector3 u = helper.cross(n).normalized();
			const Vector3 v = n.cross(u);
			std::vector<Profile2D> flat;
			flat.reserve(projected.size());
			for (const Vector3 &p : projected)
			{
				flat.push_back({(p - origin).dot(u), (p - origin).dot(v)});
			}
			if (profile_polygon_area2(flat) < 0.0f)
			{
				std::reverse(projected.begin(), projected.end());
				std::reverse(flat.begin(), flat.end());
			}
			bool removed = true;
			while (removed && flat.size() > 3)
			{
				removed = false;
				for (std::size_t i = 0; i < flat.size(); ++i)
				{
					const std::size_t prev = (i + flat.size() - 1) % flat.size();
					const std::size_t next = (i + 1) % flat.size();
					if (std::abs(profile_cross2(flat[prev], flat[i], flat[next])) <= 1.0e-6f)
					{
						flat.erase(flat.begin() + static_cast<std::ptrdiff_t>(i));
						projected.erase(projected.begin() + static_cast<std::ptrdiff_t>(i));
						removed = true;
						break;
					}
				}
			}
			if (flat.size() < 3 || std::abs(profile_polygon_area2(flat)) < 1.0e-7f || !profile_is_simple2(flat))
			{
				return false;
			}
			clean3d = projected;
			clean2d = flat;
			return true;
		}

		bool profile_is_convex2(const std::vector<Profile2D> &points)
		{
			for (std::size_t i = 0; i < points.size(); ++i)
			{
				const Profile2D &a = points[i];
				const Profile2D &b = points[(i + 1) % points.size()];
				const Profile2D &c = points[(i + 2) % points.size()];
				if (profile_cross2(a, b, c) <= 1.0e-6f)
				{
					return false;
				}
			}
			return true;
		}
	}

	bool csg_polygon_is_convex(const std::vector<CsgVertex> &vertices, const Vector3 &normal)
	{
		const std::size_t count = vertices.size();
		if (count <= 3)
		{
			return true;
		}
		const Vector3 n = normal.length_squared() > 1.0e-12f ? normal.normalized() : csg_polygon_normal(vertices);
		for (std::size_t i = 0; i < count; ++i)
		{
			const Vector3 &a = vertices[i].position;
			const Vector3 &b = vertices[(i + 1) % count].position;
			const Vector3 &c = vertices[(i + 2) % count].position;
			if ((b - a).cross(c - b).dot(n) < -1.0e-5f)
			{
				return false;
			}
		}
		return true;
	}

	bool csg_polygon_triangulate_indices(
		const std::vector<CsgVertex> &vertices,
		const Vector3 &normal,
		std::vector<std::array<int32_t, 3>> &triangles)
	{
		triangles.clear();
		const int count = static_cast<int>(vertices.size());
		if (count < 3)
		{
			return false;
		}
		const Vector3 n = normal.length_squared() > 1.0e-12f ? normal.normalized() : csg_polygon_normal(vertices);
		if (csg_polygon_is_convex(vertices, n))
		{
			triangles.reserve(static_cast<std::size_t>(count - 2));
			for (int i = 1; i + 1 < count; ++i)
			{
				triangles.push_back({0, i, i + 1});
			}
			return true;
		}
		const Vector3 helper = std::abs(n.y) < 0.9f ? Vector3(0, 1, 0) : Vector3(1, 0, 0);
		const Vector3 u = helper.cross(n).normalized();
		const Vector3 v = n.cross(u);
		const Vector3 origin = vertices[0].position;
		std::vector<Profile2D> flat;
		std::vector<int32_t> order;
		flat.reserve(static_cast<std::size_t>(count));
		order.reserve(static_cast<std::size_t>(count));
		for (int i = 0; i < count; ++i)
		{
			const Vector3 delta = vertices[static_cast<std::size_t>(i)].position - origin;
			flat.push_back({delta.dot(u), delta.dot(v)});
			order.push_back(i);
		}
		const float area = profile_polygon_area2(flat);
		if (std::abs(area) < 1.0e-8f)
		{
			return false;
		}
		if (area < 0.0f)
		{
			std::reverse(flat.begin(), flat.end());
			std::reverse(order.begin(), order.end());
		}
		std::vector<std::array<int, 3>> local;
		if (!profile_ear_clip(flat, local))
		{
			return false;
		}
		triangles.reserve(local.size());
		for (const std::array<int, 3> &tri : local)
		{
			triangles.push_back({
				order[static_cast<std::size_t>(tri[0])],
				order[static_cast<std::size_t>(tri[1])],
				order[static_cast<std::size_t>(tri[2])]});
		}
		return !triangles.empty();
	}

	namespace
	{
		bool face_point_in_polygon2(const Profile2D &p, const std::vector<Profile2D> &poly)
		{
			bool inside = false;
			const std::size_t count = poly.size();
			std::size_t j = count - 1;
			for (std::size_t i = 0; i < count; ++i)
			{
				const Profile2D &a = poly[i];
				const Profile2D &b = poly[j];
				if (((a.y > p.y) != (b.y > p.y)) &&
					(p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x))
				{
					inside = !inside;
				}
				j = i;
			}
			return inside;
		}

		bool face_points_equal(const Profile2D &a, const Profile2D &b)
		{
			return std::abs(a.x - b.x) < 1.0e-5f && std::abs(a.y - b.y) < 1.0e-5f;
		}

		float face_orient(const Profile2D &a, const Profile2D &b, const Profile2D &c)
		{
			return (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x);
		}

		bool face_point_in_triangle(const Profile2D &a, const Profile2D &b, const Profile2D &c, const Profile2D &p)
		{
			const float eps = 1.0e-6f;
			return face_orient(a, b, p) >= -eps && face_orient(b, c, p) >= -eps && face_orient(c, a, p) >= -eps;
		}

		bool face_segments_intersect(const Profile2D &a, const Profile2D &b, const Profile2D &c, const Profile2D &d)
		{
			const float eps = 1.0e-6f;
			const float d1 = face_orient(a, b, c);
			const float d2 = face_orient(a, b, d);
			const float d3 = face_orient(c, d, a);
			const float d4 = face_orient(c, d, b);
			if (((d1 > eps && d2 < -eps) || (d1 < -eps && d2 > eps)) &&
				((d3 > eps && d4 < -eps) || (d3 < -eps && d4 > eps)))
			{
				return true;
			}
			const auto on_segment = [&](const Profile2D &p, const Profile2D &q, const Profile2D &r) {
				return std::abs(face_orient(p, q, r)) <= eps &&
					   r.x >= std::min(p.x, q.x) - eps && r.x <= std::max(p.x, q.x) + eps &&
					   r.y >= std::min(p.y, q.y) - eps && r.y <= std::max(p.y, q.y) + eps;
			};
			return on_segment(a, b, c) || on_segment(a, b, d) || on_segment(c, d, a) || on_segment(c, d, b);
		}

		void face_plane_basis(const Vector3 &normal, Vector3 &u, Vector3 &v)
		{
			const Vector3 n = normal.length_squared() > 1.0e-12f ? normal.normalized() : Vector3(0, 1, 0);
			const Vector3 helper = std::abs(n.y) < 0.9f ? Vector3(0, 1, 0) : Vector3(1, 0, 0);
			u = helper.cross(n).normalized();
			v = n.cross(u);
		}

		bool face_loops_intersect(const std::vector<Profile2D> &a, const std::vector<Profile2D> &b)
		{
			for (std::size_t i = 0; i < a.size(); ++i)
			{
				const Profile2D &a0 = a[i];
				const Profile2D &a1 = a[(i + 1) % a.size()];
				for (std::size_t j = 0; j < b.size(); ++j)
				{
					const Profile2D &b0 = b[j];
					const Profile2D &b1 = b[(j + 1) % b.size()];
					if (face_segments_intersect(a0, a1, b0, b1))
					{
						return true;
					}
				}
			}
			return false;
		}
	}

	bool csg_triangulate_face_with_holes(
		const std::vector<CsgVertex> &vertices,
		const std::vector<int32_t> &loop_sizes,
		const Vector3 &normal,
		std::vector<std::array<int32_t, 3>> &triangles)
	{
		triangles.clear();
		if (loop_sizes.size() < 2 || vertices.size() < 6)
		{
			return false;
		}
		int32_t total = 0;
		for (int32_t size : loop_sizes)
		{
			if (size < 3)
			{
				return false;
			}
			total += size;
		}
		if (static_cast<std::size_t>(total) != vertices.size())
		{
			return false;
		}
		const Vector3 n = normal.length_squared() > 1.0e-12f ? normal.normalized() : csg_polygon_normal(vertices);
		Vector3 u;
		Vector3 v;
		face_plane_basis(n, u, v);
		const Vector3 origin = vertices[0].position;
		const auto project = [&](const Vector3 &p) -> Profile2D {
			const Vector3 delta = p - origin;
			return Profile2D{delta.dot(u), delta.dot(v)};
		};
		std::vector<std::vector<int32_t>> loops(loop_sizes.size());
		std::vector<std::vector<Profile2D>> loop_points(loop_sizes.size());
		double material_area = 0.0;
		int32_t offset = 0;
		for (std::size_t l = 0; l < loop_sizes.size(); ++l)
		{
			std::vector<int32_t> ids;
			ids.reserve(static_cast<std::size_t>(loop_sizes[l]));
			std::vector<Profile2D> pts;
			pts.reserve(static_cast<std::size_t>(loop_sizes[l]));
			for (int32_t k = 0; k < loop_sizes[l]; ++k)
			{
				const int32_t id = offset + k;
				ids.push_back(id);
				pts.push_back(project(vertices[static_cast<std::size_t>(id)].position));
			}
			offset += loop_sizes[l];
			if (!profile_is_simple2(pts))
			{
				return false;
			}
			const float area = profile_polygon_area2(pts);
			if (std::abs(area) < 1.0e-8f)
			{
				return false;
			}
			if (l == 0)
			{
				if (area < 0.0f)
				{
					std::reverse(ids.begin(), ids.end());
					std::reverse(pts.begin(), pts.end());
				}
				material_area += static_cast<double>(profile_polygon_area2(pts));
			}
			else
			{
				if (area > 0.0f)
				{
					std::reverse(ids.begin(), ids.end());
					std::reverse(pts.begin(), pts.end());
				}
				// Validate hole containment and non-intersection with other loops.
				for (const Profile2D &hp : pts)
				{
					if (!face_point_in_polygon2(hp, loop_points[0]))
					{
						return false;
					}
				}
				if (face_loops_intersect(pts, loop_points[0]))
				{
					return false;
				}
				for (std::size_t prev = 1; prev < l; ++prev)
				{
					if (face_loops_intersect(pts, loop_points[prev]))
					{
						return false;
					}
					if (face_point_in_polygon2(pts[0], loop_points[prev]) || face_point_in_polygon2(loop_points[prev][0], pts))
					{
						return false;
					}
				}
				material_area += static_cast<double>(profile_polygon_area2(pts));
			}
			loops[l] = std::move(ids);
			loop_points[l] = std::move(pts);
		}
		if (material_area <= 1.0e-8)
		{
			return false;
		}
		struct HoleNode
		{
			int32_t src;
			Profile2D p;
		};
		const auto make_node = [&](int32_t src) -> HoleNode {
			return {src, project(vertices[static_cast<std::size_t>(src)].position)};
		};
		std::vector<HoleNode> outer;
		outer.reserve(vertices.size() * 2);
		for (int32_t src : loops[0])
		{
			outer.push_back(make_node(src));
		}
		// Merge each hole into the outer loop with a visible bridge (two shared endpoints).
		for (std::size_t l = 1; l < loops.size(); ++l)
		{
			std::vector<HoleNode> hole;
			hole.reserve(loops[l].size());
			for (int32_t src : loops[l])
			{
				hole.push_back(make_node(src));
			}
			int best_m = 0;
			for (int i = 1; i < static_cast<int>(hole.size()); ++i)
			{
				if (hole[i].p.x > hole[best_m].p.x ||
					(std::abs(hole[i].p.x - hole[best_m].p.x) <= 1.0e-6f && hole[i].p.y > hole[best_m].p.y))
				{
					best_m = i;
				}
			}
			const Profile2D m = hole[best_m].p;
			int best_vi = -1;
			double best_dist = 1.0e30;
			const int outer_count = static_cast<int>(outer.size());
			for (int vi = 0; vi < outer_count; ++vi)
			{
				const Profile2D vp = outer[vi].p;
				if (face_points_equal(m, vp))
				{
					continue;
				}
				const double dist = static_cast<double>(m.x - vp.x) * (m.x - vp.x) + static_cast<double>(m.y - vp.y) * (m.y - vp.y);
				if (dist >= best_dist)
				{
					continue;
				}
				bool blocked = false;
				// Current outer polygon edges.
				for (int e = 0; e < outer_count && !blocked; ++e)
				{
					const Profile2D &a = outer[e].p;
					const Profile2D &b = outer[(e + 1) % outer_count].p;
					if (face_points_equal(a, vp) || face_points_equal(b, vp) || face_points_equal(a, m) || face_points_equal(b, m))
					{
						continue;
					}
					if (face_segments_intersect(m, vp, a, b))
					{
						blocked = true;
					}
				}
				// Remaining/current hole edges.
				for (std::size_t hl = l; hl < loops.size() && !blocked; ++hl)
				{
					const int hcount = static_cast<int>(loops[hl].size());
					for (int e = 0; e < hcount && !blocked; ++e)
					{
						const int32_t sa = loops[hl][static_cast<std::size_t>(e)];
						const int32_t sb = loops[hl][static_cast<std::size_t>((e + 1) % hcount)];
						const Profile2D &a = project(vertices[static_cast<std::size_t>(sa)].position);
						const Profile2D &b = project(vertices[static_cast<std::size_t>(sb)].position);
						if (face_points_equal(a, m) || face_points_equal(b, m) || face_points_equal(a, vp) || face_points_equal(b, vp))
						{
							continue;
						}
						if (face_segments_intersect(m, vp, a, b))
						{
							blocked = true;
						}
					}
				}
				if (!blocked)
				{
					best_dist = dist;
					best_vi = vi;
				}
			}
			if (best_vi < 0)
			{
				return false;
			}
			std::vector<HoleNode> merged;
			merged.reserve(outer.size() + hole.size() + 2);
			merged.insert(merged.end(), outer.begin(), outer.begin() + best_vi + 1);
			merged.push_back(hole[static_cast<std::size_t>(best_m)]);
			for (int k = 1; k < static_cast<int>(hole.size()); ++k)
			{
				merged.push_back(hole[static_cast<std::size_t>((best_m + k) % static_cast<int>(hole.size()))]);
			}
			merged.push_back(hole[static_cast<std::size_t>(best_m)]);
			merged.push_back(outer[static_cast<std::size_t>(best_vi)]);
			merged.insert(merged.end(), outer.begin() + best_vi + 1, outer.end());
			outer.swap(merged);
		}
		// Ear clip the bridged simple polygon.
		std::vector<int32_t> remaining;
		remaining.reserve(outer.size());
		for (int i = 0; i < static_cast<int>(outer.size()); ++i)
		{
			remaining.push_back(i);
		}
		double triangle_area = 0.0;
		int guard = 0;
		const int guard_limit = static_cast<int>(outer.size()) * static_cast<int>(outer.size()) * 4 + 16;
		while (remaining.size() > 3 && guard < guard_limit)
		{
			++guard;
			bool clipped = false;
			const int n = static_cast<int>(remaining.size());
			for (int i = 0; i < n; ++i)
			{
				const int32_t ip = remaining[static_cast<std::size_t>((i + n - 1) % n)];
				const int32_t ic = remaining[static_cast<std::size_t>(i)];
				const int32_t inx = remaining[static_cast<std::size_t>((i + 1) % n)];
				const Profile2D &a = outer[static_cast<std::size_t>(ip)].p;
				const Profile2D &b = outer[static_cast<std::size_t>(ic)].p;
				const Profile2D &c = outer[static_cast<std::size_t>(inx)].p;
				const float area2 = face_orient(a, b, c);
				if (area2 <= 1.0e-9f)
				{
					continue;
				}
				bool contains = false;
				for (int j = 0; j < n; ++j)
				{
					const int32_t io = remaining[static_cast<std::size_t>(j)];
					if (io == ip || io == ic || io == inx)
					{
						continue;
					}
					const Profile2D &p = outer[static_cast<std::size_t>(io)].p;
					if (face_points_equal(p, a) || face_points_equal(p, b) || face_points_equal(p, c))
					{
						continue;
					}
					if (face_point_in_triangle(a, b, c, p))
					{
						contains = true;
						break;
					}
				}
				if (contains)
				{
					continue;
				}
				triangles.push_back({
					outer[static_cast<std::size_t>(ip)].src,
					outer[static_cast<std::size_t>(ic)].src,
					outer[static_cast<std::size_t>(inx)].src});
				triangle_area += static_cast<double>(area2) * 0.5;
				remaining.erase(remaining.begin() + i);
				clipped = true;
				break;
			}
			if (!clipped)
			{
				return false;
			}
		}
		if (remaining.size() == 3)
		{
			const HoleNode &a = outer[static_cast<std::size_t>(remaining[0])];
			const HoleNode &b = outer[static_cast<std::size_t>(remaining[1])];
			const HoleNode &c = outer[static_cast<std::size_t>(remaining[2])];
			const float area2 = face_orient(a.p, b.p, c.p);
			if (area2 <= 1.0e-9f)
			{
				return false;
			}
			triangles.push_back({a.src, b.src, c.src});
			triangle_area += static_cast<double>(area2) * 0.5;
		}
		if (triangles.empty() || std::abs(triangle_area - material_area) > std::max(1.0e-4, material_area * 0.01))
		{
			triangles.clear();
			return false;
		}
		return true;
	}

	bool csg_face_with_holes_is_valid(
		const std::vector<Vector3> &outer,
		const std::vector<std::vector<Vector3>> &holes,
		const Vector3 &normal)
	{
		if (outer.size() < 3 || normal.length_squared() < 1.0e-12f)
		{
			return false;
		}
		Vector3 u;
		Vector3 v;
		face_plane_basis(normal, u, v);
		const Vector3 origin = outer[0];
		const auto project = [&](const Vector3 &p) -> Profile2D {
			const Vector3 delta = p - origin;
			return Profile2D{delta.dot(u), delta.dot(v)};
		};
		std::vector<Profile2D> outer2;
		outer2.reserve(outer.size());
		for (const Vector3 &p : outer)
		{
			if (!std::isfinite(p.x) || !std::isfinite(p.y) || !std::isfinite(p.z))
			{
				return false;
			}
			outer2.push_back(project(p));
		}
		if (!profile_is_simple2(outer2) || std::abs(profile_polygon_area2(outer2)) < 1.0e-8f)
		{
			return false;
		}
		std::vector<std::vector<Profile2D>> hole2;
		hole2.reserve(holes.size());
		for (const std::vector<Vector3> &hole : holes)
		{
			if (hole.size() < 3)
			{
				return false;
			}
			std::vector<Profile2D> pts;
			pts.reserve(hole.size());
			for (const Vector3 &p : hole)
			{
				if (!std::isfinite(p.x) || !std::isfinite(p.y) || !std::isfinite(p.z))
				{
					return false;
				}
				if (std::abs((p - origin).dot(normal.normalized())) > 2.0e-3f)
				{
					return false;
				}
				pts.push_back(project(p));
			}
			if (!profile_is_simple2(pts) || std::abs(profile_polygon_area2(pts)) < 1.0e-8f)
			{
				return false;
			}
			for (const Profile2D &hp : pts)
			{
				if (!face_point_in_polygon2(hp, outer2))
				{
					return false;
				}
			}
			if (face_loops_intersect(pts, outer2))
			{
				return false;
			}
			for (const std::vector<Profile2D> &prev : hole2)
			{
				if (face_loops_intersect(pts, prev) || face_point_in_polygon2(pts[0], prev) || face_point_in_polygon2(prev[0], pts))
				{
					return false;
				}
			}
			hole2.push_back(std::move(pts));
		}
		// Ensure triangulation itself succeeds (covers nested/overlapping degenerate cases).
		std::vector<CsgVertex> flat;
		std::vector<int32_t> sizes;
		flat.reserve(outer.size());
		for (const Vector3 &p : outer)
		{
			flat.push_back({p, Vector2(0, 0)});
		}
		sizes.push_back(static_cast<int32_t>(outer.size()));
		for (const std::vector<Vector3> &hole : holes)
		{
			for (const Vector3 &p : hole)
			{
				flat.push_back({p, Vector2(0, 0)});
			}
			sizes.push_back(static_cast<int32_t>(hole.size()));
		}
		std::vector<std::array<int32_t, 3>> triangles;
		return csg_triangulate_face_with_holes(flat, sizes, normal, triangles);
	}

	std::vector<CsgPolygon> csg_triangulate_concave_polygon(const CsgPolygon &polygon)
	{
		if (polygon.vertices.size() < 4 || csg_polygon_is_convex(polygon.vertices, polygon.plane.normal))
		{
			return {polygon};
		}
		std::vector<std::array<int32_t, 3>> indices;
		if (!csg_polygon_triangulate_indices(polygon.vertices, polygon.plane.normal, indices))
		{
			return {polygon};
		}
		std::vector<CsgPolygon> pieces;
		pieces.reserve(indices.size());
		for (const std::array<int32_t, 3> &tri : indices)
		{
			CsgPolygon piece;
			piece.plane = polygon.plane;
			piece.slot = polygon.slot;
			piece.name = polygon.name;
			piece.vertices.reserve(3);
			for (int32_t corner = 0; corner < 3; ++corner)
			{
				piece.vertices.push_back(polygon.vertices[static_cast<std::size_t>(tri[static_cast<std::size_t>(corner)])]);
			}
			pieces.push_back(std::move(piece));
		}
		return pieces;
	}

	bool csg_profile_is_valid(const std::vector<Vector3> &profile, const Vector3 &plane_normal)
	{
		std::vector<Vector3> clean3d;
		std::vector<Profile2D> clean2d;
		return prepare_profile_data(profile, plane_normal, clean3d, clean2d);
	}

	std::vector<CsgPolygon> csg_make_profile_prism(const std::vector<Vector3> &profile, const Vector3 &plane_normal, float depth, const std::string &slot)
	{
		if (std::abs(depth) < 1.0e-5f)
		{
			return {};
		}
		std::vector<Vector3> clean3d;
		std::vector<Profile2D> clean2d;
		if (!prepare_profile_data(profile, plane_normal, clean3d, clean2d))
		{
			return {};
		}
		const Vector3 normal = plane_normal.normalized();
		if (profile_is_convex2(clean2d))
		{
			return csg_make_prism(clean3d, normal, depth, slot);
		}
		std::vector<std::array<int, 3>> triangles;
		if (!profile_ear_clip(clean2d, triangles))
		{
			return {};
		}
		std::vector<CsgPolygon> result;
		for (const std::array<int, 3> &tri : triangles)
		{
			const std::vector<Vector3> tri_points = {
				clean3d[static_cast<std::size_t>(tri[0])],
				clean3d[static_cast<std::size_t>(tri[1])],
				clean3d[static_cast<std::size_t>(tri[2])]};
			std::vector<CsgPolygon> prism = csg_make_prism(tri_points, normal, depth, slot);
			result = result.empty() ? std::move(prism) : csg_cleanup(csg_union(result, prism));
		}
		return result;
	}

	bool csg_polygons_in_unit_cube(const std::vector<CsgPolygon> &polygons, float tolerance)
	{
		for (const CsgPolygon &polygon : polygons)
		{
			for (const CsgVertex &vertex : polygon.vertices)
			{
				const Vector3 &p = vertex.position;
				if (!std::isfinite(p.x) || !std::isfinite(p.y) || !std::isfinite(p.z))
				{
					return false;
				}
				if (p.x < -tolerance || p.x > 1.0f + tolerance ||
					p.y < -tolerance || p.y > 1.0f + tolerance ||
					p.z < -tolerance || p.z > 1.0f + tolerance)
				{
					return false;
				}
			}
		}
		return true;
	}

	std::vector<CsgPolygon> csg_make_prism(const std::vector<Vector3> &profile, const Vector3 &plane_normal, float depth, const std::string &slot)
	{
		std::vector<CsgPolygon> polygons;
		if (profile.size() < 3 || std::abs(depth) < 1.0e-5f)
		{
			return polygons;
		}
		const Vector3 normal = plane_normal.normalized();
		std::vector<Vector3> points = profile;
		// Orient the profile counter-clockwise around the plane normal.
		{
			std::vector<CsgVertex> probe;
			for (const Vector3 &p : points)
			{
				probe.push_back({p, {0, 0}});
			}
			if (csg_polygon_normal(probe).dot(normal) < 0.0f)
			{
				std::reverse(points.begin(), points.end());
			}
		}
		const bool positive = depth > 0.0f;
		const Vector3 offset = normal * depth;
		// UV basis over the profile bounding box.
		Vector3 u_axis{1, 0, 0};
		for (std::size_t i = 1; i < points.size(); ++i)
		{
			const Vector3 edge = points[i] - points[0];
			if (edge.length() > 1.0e-5f)
			{
				u_axis = edge.normalized();
				break;
			}
		}
		const Vector3 v_axis = normal.cross(u_axis).normalized();
		float min_u = 1.0e9f;
		float max_u = -1.0e9f;
		float min_v = 1.0e9f;
		float max_v = -1.0e9f;
		const Vector3 origin = points[0];
		for (const Vector3 &p : points)
		{
			const float u = (p - origin).dot(u_axis);
			const float v = (p - origin).dot(v_axis);
			min_u = std::min(min_u, u);
			max_u = std::max(max_u, u);
			min_v = std::min(min_v, v);
			max_v = std::max(max_v, v);
		}
		const float span_u = std::max(1.0e-5f, max_u - min_u);
		const float span_v = std::max(1.0e-5f, max_v - min_v);
		const auto make_uv = [&](const Vector3 &p) -> Vector2 {
			return {
				std::clamp(((p - origin).dot(u_axis) - min_u) / span_u, 0.0f, 1.0f),
				std::clamp(1.0f - ((p - origin).dot(v_axis) - min_v) / span_v, 0.0f, 1.0f)};
		};
		const auto make_polygon = [&](const std::vector<Vector3> &positions) {
			CsgPolygon polygon;
			polygon.slot = slot;
			polygon.vertices.reserve(positions.size());
			for (const Vector3 &p : positions)
			{
				polygon.vertices.push_back({p, make_uv(p)});
			}
			polygon.plane = plane_from_vertices(polygon.vertices);
			polygons.push_back(std::move(polygon));
		};
		// Caps
		std::vector<Vector3> base_cap = points;
		std::vector<Vector3> far_cap;
		far_cap.reserve(points.size());
		for (const Vector3 &p : points)
		{
			far_cap.push_back(p + offset);
		}
		if (positive)
		{
			// The base cap faces against the extrusion direction.
			std::reverse(base_cap.begin(), base_cap.end());
		}
		else
		{
			std::reverse(far_cap.begin(), far_cap.end());
		}
		make_polygon(base_cap);
		make_polygon(far_cap);
		// Sides
		const std::size_t count = points.size();
		for (std::size_t i = 0; i < count; ++i)
		{
			const Vector3 &a = points[i];
			const Vector3 &b = points[(i + 1) % count];
			std::vector<Vector3> side;
			if (positive)
			{
				side = {a, b, b + offset, a + offset};
			}
			else
			{
				side = {b, a, a + offset, b + offset};
			}
			make_polygon(side);
		}
		return polygons;
	}

	std::vector<CsgPolygon> csg_union(const std::vector<CsgPolygon> &a, const std::vector<CsgPolygon> &b)
	{
		if (a.empty())
		{
			return b;
		}
		if (b.empty())
		{
			return a;
		}
		BspNode node_a;
		node_a.build(a);
		BspNode node_b;
		node_b.build(b);
		node_a.clip_to(node_b);
		node_b.clip_to(node_a);
		node_b.invert();
		node_b.clip_to(node_a);
		node_b.invert();
		node_a.build(node_b.all_polygons());
		return csg_cleanup(node_a.all_polygons());
	}

	std::vector<CsgPolygon> csg_subtract(const std::vector<CsgPolygon> &a, const std::vector<CsgPolygon> &b)
	{
		if (a.empty() || b.empty())
		{
			return a;
		}
		BspNode node_a;
		node_a.build(a);
		BspNode node_b;
		node_b.build(b);
		node_a.invert();
		node_a.clip_to(node_b);
		node_b.clip_to(node_a);
		node_b.invert();
		node_b.clip_to(node_a);
		node_b.invert();
		node_a.build(node_b.all_polygons());
		node_a.invert();
		return csg_cleanup(node_a.all_polygons());
	}

	std::vector<CsgPolygon> csg_cleanup(const std::vector<CsgPolygon> &polygons)
	{
		std::vector<CsgPolygon> cleaned;
		cleaned.reserve(polygons.size());
		for (const CsgPolygon &polygon : polygons)
		{
			CsgPolygon current;
			current.slot = polygon.slot;
			current.name = polygon.name;
			for (const CsgVertex &vertex : polygon.vertices)
			{
				if (!current.vertices.empty() && (current.vertices.back().position - vertex.position).length() < 1.0e-6f)
				{
					continue;
				}
				current.vertices.push_back(vertex);
			}
			if (current.vertices.size() >= 2 && (current.vertices.front().position - current.vertices.back().position).length() < 1.0e-6f)
			{
				current.vertices.pop_back();
			}
			if (current.vertices.size() < 3)
			{
				continue;
			}
			if (csg_polygon_area(current.vertices) < 1.0e-8f)
			{
				continue;
			}
			current.plane = plane_from_vertices(current.vertices);
			cleaned.push_back(std::move(current));
		}
		return cleaned;
	}

	bool csg_is_full_unit_cube(const std::vector<CsgPolygon> &polygons, float epsilon)
	{
		if (polygons.size() != 6)
		{
			return false;
		}
		int mask = 0;
		for (const CsgPolygon &polygon : polygons)
		{
			if (polygon.vertices.size() != 4)
			{
				return false;
			}
			const Vector3 normal = polygon.plane.normal;
			const float ax = std::abs(normal.x);
			const float ay = std::abs(normal.y);
			const float az = std::abs(normal.z);
			int axis = 0;
			if (ay >= ax && ay >= az)
			{
				axis = 1;
			}
			else if (az >= ax && az >= ay)
			{
				axis = 2;
			}
			const float component = axis == 0 ? normal.x : (axis == 1 ? normal.y : normal.z);
			if (std::abs(component) < 0.999f)
			{
				return false;
			}
			const bool positive = component > 0.0f;
			const int bit = axis * 2 + (positive ? 0 : 1);
			if ((mask & (1 << bit)) != 0)
			{
				return false;
			}
			mask |= 1 << bit;
			const float plane_coordinate = positive ? 1.0f : 0.0f;
			for (const CsgVertex &vertex : polygon.vertices)
			{
				const Vector3 &p = vertex.position;
				const float coord = axis == 0 ? p.x : (axis == 1 ? p.y : p.z);
				if (std::abs(coord - plane_coordinate) > epsilon)
				{
					return false;
				}
				const float limit_min = axis == 0 ? 0.0f : 0.0f;
				const float limit_max = 1.0f;
				if (p.x < limit_min - epsilon || p.x > limit_max + epsilon || p.y < limit_min - epsilon || p.y > limit_max + epsilon || p.z < limit_min - epsilon || p.z > limit_max + epsilon)
				{
					return false;
				}
			}
		}
		return mask == 0x3f;
	}

	CsgShapeAnalysis csg_analyze_shape(const std::vector<CsgPolygon> &polygons)
	{
		CsgShapeAnalysis analysis;
		analysis.polygon_count = static_cast<int>(polygons.size());
		if (polygons.empty())
		{
			return analysis;
		}
		struct EdgeRef
		{
			int polygon = 0;
			Vector3 a{};
			Vector3 b{};
			Vector3 dir{};
			float length = 0.0f;
			float matched = 0.0f;
		};
		std::vector<EdgeRef> edges;
		for (int index = 0; index < static_cast<int>(polygons.size()); ++index)
		{
			const auto &vertices = polygons[static_cast<std::size_t>(index)].vertices;
			const std::size_t count = vertices.size();
			for (std::size_t i = 0; i < count; ++i)
			{
				const Vector3 &a = vertices[i].position;
				const Vector3 &b = vertices[(i + 1) % count].position;
				const float length = (b - a).length();
				if (length > 1.0e-6f)
				{
					edges.push_back({index, a, b, (b - a) / length, length, 0.0f});
				}
			}
		}
		DisjointSet sets(static_cast<int>(polygons.size()));
		for (std::size_t i = 0; i < edges.size(); ++i)
		{
			for (std::size_t j = i + 1; j < edges.size(); ++j)
			{
				EdgeRef &first = edges[i];
				EdgeRef &second = edges[j];
				if (first.polygon == second.polygon)
				{
					continue;
				}
				if (first.dir.cross(second.dir).length() > 2.0e-3f)
				{
					continue;
				}
				if ((second.a - first.a).cross(first.dir).length() > 2.0e-3f || (second.b - first.a).cross(first.dir).length() > 2.0e-3f)
				{
					continue;
				}
				const float t0 = (second.a - first.a).dot(first.dir);
				const float t1 = (second.b - first.a).dot(first.dir);
				const float low = std::max(0.0f, std::min(t0, t1));
				const float high = std::min(first.length, std::max(t0, t1));
				const float overlap = high - low;
				if (overlap <= 1.0e-4f)
				{
					continue;
				}
				sets.unite(first.polygon, second.polygon);
				if (first.dir.dot(second.dir) < 0.0f)
				{
					first.matched += overlap;
					second.matched += overlap;
				}
			}
		}
		for (const EdgeRef &edge : edges)
		{
			if (edge.matched < edge.length - 2.0e-3f)
			{
				analysis.closed = false;
				break;
			}
		}
		std::map<int, CsgShell> shells;
		for (int index = 0; index < static_cast<int>(polygons.size()); ++index)
		{
			const auto &vertices = polygons[static_cast<std::size_t>(index)].vertices;
			const int root = sets.find(index);
			CsgShell &shell = shells[root];
			shell.polygon_count += 1;
			analysis.triangle_count += static_cast<int>(vertices.size()) - 2;
			const Vector3 &v0 = vertices[0].position;
			for (std::size_t i = 1; i + 1 < vertices.size(); ++i)
			{
				const Vector3 &v1 = vertices[i].position;
				const Vector3 &v2 = vertices[i + 1].position;
				shell.signed_volume += static_cast<double>(v0.dot(v1.cross(v2))) / 6.0;
				shell.area += static_cast<double>((v1 - v0).cross(v2 - v0).length()) * 0.5;
			}
		}
		for (auto &[root, shell] : shells)
		{
			(void)root;
			shell.outer = shell.signed_volume > 1.0e-9;
			if (shell.outer)
			{
				analysis.outer_shells += 1;
			}
			else
			{
				analysis.inner_shells += 1;
			}
			analysis.material_volume += shell.signed_volume;
			analysis.shells.push_back(shell);
		}
		return analysis;
	}

	bool csg_point_inside(const std::vector<CsgPolygon> &polygons, const Vector3 &point)
	{
		const Vector3 ray_direction = Vector3{0.5773f, 0.6123f, 0.5401f}.normalized();
		int hits = 0;
		for (const CsgPolygon &polygon : polygons)
		{
			const auto &vertices = polygon.vertices;
			if (vertices.size() < 3)
			{
				continue;
			}
			const Vector3 &v0 = vertices[0].position;
			for (std::size_t i = 1; i + 1 < vertices.size(); ++i)
			{
				const Vector3 &v1 = vertices[i].position;
				const Vector3 &v2 = vertices[i + 1].position;
				const Vector3 edge1 = v1 - v0;
				const Vector3 edge2 = v2 - v0;
				const Vector3 pvec = ray_direction.cross(edge2);
				const float det = edge1.dot(pvec);
				if (std::abs(det) < 1.0e-9f)
				{
					continue;
				}
				const float inv_det = 1.0f / det;
				const Vector3 tvec = point - v0;
				const float u = tvec.dot(pvec) * inv_det;
				if (u < 0.0f || u > 1.0f)
				{
					continue;
				}
				const Vector3 qvec = tvec.cross(edge1);
				const float v = ray_direction.dot(qvec) * inv_det;
				if (v < 0.0f || u + v > 1.0f)
				{
					continue;
				}
				const float t = edge2.dot(qvec) * inv_det;
				if (t > 1.0e-5f)
				{
					++hits;
				}
			}
		}
		return (hits % 2) == 1;
	}
}
