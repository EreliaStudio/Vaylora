#pragma once

#include <array>
#include <cstdint>
#include <string>
#include <vector>

#include <godot_cpp/variant/vector2.hpp>
#include <godot_cpp/variant/vector3.hpp>

namespace vx
{
	using godot::Vector2;
	using godot::Vector3;

	struct CsgPlane
	{
		Vector3 normal{0.0f, 1.0f, 0.0f};
		float w = 0.0f;

		[[nodiscard]] float distance(const Vector3 &point) const noexcept
		{
			return normal.dot(point) - w;
		}
		void flip() noexcept
		{
			normal = -normal;
			w = -w;
		}
	};

	struct CsgVertex
	{
		Vector3 position{};
		Vector2 uv{};
	};

	struct CsgPolygon
	{
		std::vector<CsgVertex> vertices;
		CsgPlane plane;
		std::string slot;
		std::string name;
	};

	[[nodiscard]] Vector3 csg_polygon_normal(const std::vector<CsgVertex> &vertices);
	[[nodiscard]] float csg_polygon_area(const std::vector<CsgVertex> &vertices);
	// Convexity (collinear edges allowed) and ear-clipped triangulation indices for simple
	// convex or concave planar polygons. Convex polygons use a fan matching the renderer.
	[[nodiscard]] bool csg_polygon_is_convex(const std::vector<CsgVertex> &vertices, const Vector3 &normal);
	[[nodiscard]] bool csg_polygon_triangulate_indices(
		const std::vector<CsgVertex> &vertices,
		const Vector3 &normal,
		std::vector<std::array<int32_t, 3>> &triangles);
	// Non-convex polygons are split into triangles (UVs/slot/name preserved); convex polygons
	// are returned as-is so quads/triangles keep their existing bake layout.
	[[nodiscard]] std::vector<CsgPolygon> csg_triangulate_concave_polygon(const CsgPolygon &polygon);
	// Polygon-with-holes ear clipping. `vertices` flattens the outer loop followed by each
	// hole loop; `loop_sizes[0]` is the outer loop size, the rest are hole loop sizes.
	// Returned triangles index the flattened vertex list and cover outer minus holes.
	[[nodiscard]] bool csg_triangulate_face_with_holes(
		const std::vector<CsgVertex> &vertices,
		const std::vector<int32_t> &loop_sizes,
		const Vector3 &normal,
		std::vector<std::array<int32_t, 3>> &triangles);
	[[nodiscard]] bool csg_face_with_holes_is_valid(
		const std::vector<Vector3> &outer,
		const std::vector<std::vector<Vector3>> &holes,
		const Vector3 &normal);
	[[nodiscard]] std::vector<CsgPolygon> csg_make_box(
		const Vector3 &minimum,
		const Vector3 &maximum,
		const std::string &side_slot = "side",
		const std::string &top_slot = "top",
		const std::string &bottom_slot = "bottom");
	// Closed prism starting on the profile plane. depth > 0 extrudes along the
	// face normal, depth < 0 extrudes against it (pocket / hole cutter).
	[[nodiscard]] std::vector<CsgPolygon> csg_make_prism(
		const std::vector<Vector3> &profile,
		const Vector3 &plane_normal,
		float depth,
		const std::string &slot);
	// Free drawn profile (simple polygon, convex or concave) on a support plane.
	// Invalid/non-coplanar/self-intersecting profiles return false / empty output.
	[[nodiscard]] bool csg_profile_is_valid(
		const std::vector<Vector3> &profile,
		const Vector3 &plane_normal);
	// Convex profiles build one prism; concave profiles are ear-clipped into
	// convex triangle prisms and unioned. depth follows csg_make_prism sign rules.
	[[nodiscard]] std::vector<CsgPolygon> csg_make_profile_prism(
		const std::vector<Vector3> &profile,
		const Vector3 &plane_normal,
		float depth,
		const std::string &slot);
	[[nodiscard]] bool csg_polygons_in_unit_cube(
		const std::vector<CsgPolygon> &polygons,
		float tolerance = 1.0e-3f);
	[[nodiscard]] std::vector<CsgPolygon> csg_union(
		const std::vector<CsgPolygon> &a,
		const std::vector<CsgPolygon> &b);
	[[nodiscard]] std::vector<CsgPolygon> csg_subtract(
		const std::vector<CsgPolygon> &a,
		const std::vector<CsgPolygon> &b);
	[[nodiscard]] std::vector<CsgPolygon> csg_cleanup(const std::vector<CsgPolygon> &polygons);
	[[nodiscard]] bool csg_is_full_unit_cube(const std::vector<CsgPolygon> &polygons, float epsilon = 1.0e-3f);

	struct CsgShell
	{
		bool outer = true;
		double signed_volume = 0.0;
		double area = 0.0;
		int polygon_count = 0;
	};

	struct CsgShapeAnalysis
	{
		std::vector<CsgShell> shells;
		double material_volume = 0.0;
		int polygon_count = 0;
		int triangle_count = 0;
		bool closed = true;
		int outer_shells = 0;
		int inner_shells = 0;
	};

	[[nodiscard]] CsgShapeAnalysis csg_analyze_shape(const std::vector<CsgPolygon> &polygons);
	[[nodiscard]] bool csg_point_inside(const std::vector<CsgPolygon> &polygons, const Vector3 &point);
}
