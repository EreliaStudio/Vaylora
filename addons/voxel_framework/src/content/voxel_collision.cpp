#include "voxel_collision.hpp"

#include <algorithm>
#include <bit>
#include <cmath>
#include <cstring>
#include <limits>
#include <map>
#include <numbers>
#include <tuple>
#include <utility>

#include <godot_cpp/classes/base_material3d.hpp>
#include <godot_cpp/classes/standard_material3d.hpp>
#include <godot_cpp/core/class_db.hpp>

namespace vx
{
	namespace
	{
		bool extract_positions(const godot::Variant &entry, std::vector<Vector3> &positions)
		{
			if (entry.get_type() != godot::Variant::DICTIONARY)
			{
				return false;
			}
			const godot::Dictionary dict = entry;
			if (!dict.has("positions"))
			{
				return false;
			}
			const godot::Variant values = dict["positions"];
			if (values.get_type() == godot::Variant::PACKED_VECTOR3_ARRAY)
			{
				const godot::PackedVector3Array array = values;
				positions.clear();
				positions.reserve(static_cast<std::size_t>(array.size()));
				for (int64_t i = 0; i < array.size(); ++i)
				{
					positions.push_back(array[i]);
				}
				return true;
			}
			if (values.get_type() == godot::Variant::ARRAY)
			{
				const godot::Array array = values;
				positions.clear();
				positions.reserve(static_cast<std::size_t>(array.size()));
				for (int64_t i = 0; i < array.size(); ++i)
				{
					const godot::Variant point = array[i];
					if (point.get_type() == godot::Variant::VECTOR3)
					{
						positions.push_back(Vector3(point));
					}
					else if (point.get_type() == godot::Variant::ARRAY)
					{
						const godot::Array coordinates = point;
						if (coordinates.size() < 3)
						{
							return false;
						}
						positions.push_back(Vector3(static_cast<float>(coordinates[0]), static_cast<float>(coordinates[1]), static_cast<float>(coordinates[2])));
					}
					else
					{
						return false;
					}
				}
				return true;
			}
			return false;
		}

		godot::PackedVector3Array to_packed(const std::vector<Vector3> &values)
		{
			godot::PackedVector3Array result;
			result.resize(static_cast<int64_t>(values.size()));
			for (std::size_t i = 0; i < values.size(); ++i)
			{
				result[static_cast<int64_t>(i)] = values[i];
			}
			return result;
		}

		godot::PackedInt32Array to_packed_i32(const std::vector<int32_t> &values)
		{
			godot::PackedInt32Array result;
			result.resize(static_cast<int64_t>(values.size()));
			for (std::size_t i = 0; i < values.size(); ++i)
			{
				result[static_cast<int64_t>(i)] = values[i];
			}
			return result;
		}

		void hash_mix(std::uint64_t &hash, std::uint64_t value)
		{
			for (int byte = 0; byte < 8; ++byte)
			{
				hash ^= (value >> (byte * 8)) & 0xffu;
				hash *= 1099511628211ull;
			}
		}

		void hash_float(std::uint64_t &hash, float value)
		{
			hash_mix(hash, static_cast<std::uint64_t>(std::bit_cast<std::uint32_t>(value == 0.0f ? 0.0f : value)));
		}

		bool is_full_unit_boundary_face(const std::vector<Vector3> &positions, int &direction_out)
		{
			if (positions.size() != 4)
			{
				return false;
			}
			constexpr float tolerance = 1.0e-4f;
			static constexpr float corners[4][2] = {{0.0f, 0.0f}, {1.0f, 0.0f}, {1.0f, 1.0f}, {0.0f, 1.0f}};
			for (int direction = 0; direction < kDirectionCount; ++direction)
			{
				const int axis = direction / 2;
				const float plane = (direction & 1) == 0 ? 1.0f : 0.0f;
				bool on_plane = true;
				for (const Vector3 &p : positions)
				{
					const float c = axis == 0 ? p.x : (axis == 1 ? p.y : p.z);
					if (std::abs(c - plane) > tolerance)
					{
						on_plane = false;
						break;
					}
				}
				if (!on_plane)
				{
					continue;
				}
				const Vector3 normal = polygon_normal(positions);
				if (normal.dot(direction_info(direction).normal) <= 0.5f)
				{
					continue;
				}
				unsigned mask = 0;
				for (const Vector3 &p : positions)
				{
					int matched = -1;
					for (int corner = 0; corner < 4; ++corner)
					{
						const Vector2 uv = axis == 0 ? Vector2(p.y, p.z) : (axis == 1 ? Vector2(p.x, p.z) : Vector2(p.x, p.y));
						if (std::abs(uv.x - corners[corner][0]) <= tolerance && std::abs(uv.y - corners[corner][1]) <= tolerance)
						{
							matched = corner;
							break;
						}
					}
					if (matched < 0 || (mask & (1u << matched)) != 0)
					{
						return false;
					}
					mask |= 1u << matched;
				}
				if (mask == 15u)
				{
					direction_out = direction;
					return true;
				}
			}
			return false;
		}

		bool shape_has_full_face(const CollisionShapeSpec &shape, std::uint8_t orientation, int direction)
		{
			for (const std::vector<Vector3> &polygon : shape.faces[orientation & 7u])
			{
				int face_direction = -1;
				if (is_full_unit_boundary_face(polygon, face_direction) && face_direction == direction)
				{
					return true;
				}
			}
			return false;
		}

		struct GreedyRect
		{
			int u0 = 0;
			int v0 = 0;
			int u1 = 0; // inclusive
			int v1 = 0; // inclusive
		};

		std::vector<GreedyRect> greedy_rectangles(const std::vector<std::uint8_t> &occupancy, int du, int dv)
		{
			std::vector<GreedyRect> result;
			std::vector<std::uint8_t> used(occupancy.size(), 0);
			const auto at = [&](int u, int v) -> bool {
				return u >= 0 && u < du && v >= 0 && v < dv && occupancy[static_cast<std::size_t>(v) * static_cast<std::size_t>(du) + static_cast<std::size_t>(u)] != 0;
			};
			const auto is_used = [&](int u, int v) -> bool {
				return used[static_cast<std::size_t>(v) * static_cast<std::size_t>(du) + static_cast<std::size_t>(u)] != 0;
			};
			for (int v = 0; v < dv; ++v)
			{
				for (int u = 0; u < du; ++u)
				{
					if (!at(u, v) || is_used(u, v))
					{
						continue;
					}
					int u1 = u;
					while (u1 + 1 < du && at(u1 + 1, v) && !is_used(u1 + 1, v))
					{
						++u1;
					}
					int v1 = v;
					for (;;)
					{
						bool row_ok = v1 + 1 < dv;
						for (int x = u; x <= u1 && row_ok; ++x)
						{
							row_ok = at(x, v1 + 1) && !is_used(x, v1 + 1);
						}
						if (!row_ok)
						{
							break;
						}
						++v1;
					}
					for (int y = v; y <= v1; ++y)
					{
						for (int x = u; x <= u1; ++x)
						{
							used[static_cast<std::size_t>(y) * static_cast<std::size_t>(du) + static_cast<std::size_t>(x)] = 1;
						}
					}
					result.push_back({u, v, u1, v1});
				}
			}
			return result;
		}

		Vector3 plane_rectangle_corner(int direction, const Vector3 &unit_corner, int plane_coord, int u0, int u1, int v0, int v1)
		{
			const int axis = direction / 2;
			const int u_dim = axis == 0 ? 1 : 0;
			const float c[3] = {unit_corner.x, unit_corner.y, unit_corner.z};
			Vector3 result;
			float *dst[3] = {&result.x, &result.y, &result.z};
			for (int dim = 0; dim < 3; ++dim)
			{
				if (dim == axis)
				{
					*dst[dim] = static_cast<float>(plane_coord);
				}
				else if (dim == u_dim)
				{
					*dst[dim] = static_cast<float>(c[dim] != 0.0f ? u1 + 1 : u0);
				}
				else
				{
					*dst[dim] = static_cast<float>(c[dim] != 0.0f ? v1 + 1 : v0);
				}
			}
			return result;
		}
	}

	// ==================================================================
	// VoxelCollisionShape
	// ==================================================================

	void VoxelCollisionShape::_bind_methods()
	{
		godot::ClassDB::bind_method(godot::D_METHOD("set_collision_data", "data"), &VoxelCollisionShape::set_collision_data);
		godot::ClassDB::bind_method(godot::D_METHOD("get_collision_data"), &VoxelCollisionShape::get_collision_data);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::DICTIONARY, "collision_data"), "set_collision_data", "get_collision_data");
		godot::ClassDB::bind_method(godot::D_METHOD("set_polygons", "polygons"), &VoxelCollisionShape::set_polygons);
		godot::ClassDB::bind_method(godot::D_METHOD("get_polygons"), &VoxelCollisionShape::get_polygons);
		godot::ClassDB::bind_method(godot::D_METHOD("clear"), &VoxelCollisionShape::clear);
		godot::ClassDB::bind_method(godot::D_METHOD("make_box", "minimum", "maximum"), &VoxelCollisionShape::make_box, DEFVAL(godot::Vector3(0, 0, 0)), DEFVAL(godot::Vector3(1, 1, 1)));
		godot::ClassDB::bind_method(godot::D_METHOD("polygon_count"), &VoxelCollisionShape::polygon_count);
		godot::ClassDB::bind_method(godot::D_METHOD("get_polygon", "index"), &VoxelCollisionShape::get_polygon);
		godot::ClassDB::bind_method(godot::D_METHOD("validate"), &VoxelCollisionShape::validate);
		godot::ClassDB::bind_method(godot::D_METHOD("build_preview_mesh"), &VoxelCollisionShape::build_preview_mesh);
		godot::ClassDB::bind_method(godot::D_METHOD("face_centroid", "index"), &VoxelCollisionShape::face_centroid);
		godot::ClassDB::bind_method(godot::D_METHOD("face_normal", "index"), &VoxelCollisionShape::face_normal);
		godot::ClassDB::bind_method(godot::D_METHOD("push_pull_profile", "profile", "normal", "depth"), &VoxelCollisionShape::push_pull_profile);
		godot::ClassDB::bind_method(godot::D_METHOD("add_box", "minimum", "maximum"), &VoxelCollisionShape::add_box);
		godot::ClassDB::bind_method(godot::D_METHOD("subtract_box", "minimum", "maximum"), &VoxelCollisionShape::subtract_box);
		godot::ClassDB::bind_method(godot::D_METHOD("add_convex_prism", "center", "sides", "radius", "height", "rotation_y_degrees"), &VoxelCollisionShape::add_convex_prism, DEFVAL(0.0f));
		godot::ClassDB::bind_method(godot::D_METHOD("is_full_cube"), &VoxelCollisionShape::is_full_cube);
		godot::ClassDB::bind_method(godot::D_METHOD("point_inside", "point"), &VoxelCollisionShape::point_inside);
	}

	std::vector<CsgPolygon> VoxelCollisionShape::_csg_polygons() const
	{
		std::vector<CsgPolygon> result;
		result.reserve(static_cast<std::size_t>(_polygons.size()));
		for (int64_t i = 0; i < _polygons.size(); ++i)
		{
			std::vector<Vector3> positions;
			if (!extract_positions(_polygons[i], positions) || positions.size() < 3)
			{
				continue;
			}
			CsgPolygon polygon;
			polygon.vertices.reserve(positions.size());
			for (const Vector3 &p : positions)
			{
				polygon.vertices.push_back({p, Vector2(0, 0)});
			}
			polygon.plane.normal = csg_polygon_normal(polygon.vertices);
			polygon.plane.w = polygon.plane.normal.dot(polygon.vertices[0].position);
			result.push_back(std::move(polygon));
		}
		return result;
	}

	void VoxelCollisionShape::_set_csg_polygons(const std::vector<CsgPolygon> &polygons)
	{
		_polygons.clear();
		for (const CsgPolygon &polygon : polygons)
		{
			std::vector<Vector3> positions;
			positions.reserve(polygon.vertices.size());
			for (const CsgVertex &vertex : polygon.vertices)
			{
				positions.push_back(vertex.position);
			}
			godot::Dictionary dict;
			dict["positions"] = to_packed(positions);
			_polygons.push_back(dict);
		}
	}

	void VoxelCollisionShape::set_collision_data(const godot::Dictionary &data)
	{
		_polygons.clear();
		if (data.has("polygons") && (data["polygons"].get_type() == godot::Variant::ARRAY))
		{
			const godot::Array source = data["polygons"];
			for (int64_t i = 0; i < source.size(); ++i)
			{
				std::vector<Vector3> positions;
				if (extract_positions(source[i], positions) && positions.size() >= 3)
				{
					godot::Dictionary dict;
					dict["positions"] = to_packed(positions);
					_polygons.push_back(dict);
				}
			}
		}
		emit_changed();
	}

	godot::Dictionary VoxelCollisionShape::get_collision_data() const
	{
		godot::Dictionary data;
		data["polygons"] = _polygons.duplicate(true);
		return data;
	}

	void VoxelCollisionShape::set_polygons(const godot::Array &polygons)
	{
		_polygons = polygons.duplicate(true);
		emit_changed();
	}

	godot::Array VoxelCollisionShape::get_polygons() const
	{
		return _polygons;
	}

	void VoxelCollisionShape::clear()
	{
		_polygons.clear();
		emit_changed();
	}

	void VoxelCollisionShape::make_box(const godot::Vector3 &minimum, const godot::Vector3 &maximum)
	{
		const Vector3 lo(std::min(minimum.x, maximum.x), std::min(minimum.y, maximum.y), std::min(minimum.z, maximum.z));
		const Vector3 hi(std::max(minimum.x, maximum.x), std::max(minimum.y, maximum.y), std::max(minimum.z, maximum.z));
		if (hi.x - lo.x <= 1.0e-4f || hi.y - lo.y <= 1.0e-4f || hi.z - lo.z <= 1.0e-4f)
		{
			return;
		}
		_set_csg_polygons(csg_make_box(lo, hi));
		emit_changed();
	}

	int VoxelCollisionShape::polygon_count() const
	{
		return static_cast<int>(_polygons.size());
	}

	godot::Dictionary VoxelCollisionShape::get_polygon(int index) const
	{
		if (index < 0 || index >= _polygons.size())
		{
			return {};
		}
		std::vector<Vector3> positions;
		if (!extract_positions(_polygons[index], positions))
		{
			return {};
		}
		godot::Dictionary dict;
		dict["positions"] = to_packed(positions);
		return dict;
	}

	godot::Array VoxelCollisionShape::validate() const
	{
		godot::Array errors;
		if (_polygons.is_empty())
		{
			errors.push_back(godot::String("La forme de collision ne contient aucune face."));
			return errors;
		}
		constexpr float bound_tolerance = 1.0e-3f;
		for (int64_t i = 0; i < _polygons.size(); ++i)
		{
			const godot::String prefix = "Face " + godot::String::num_int64(i + 1) + godot::String(" : ");
			std::vector<Vector3> positions;
			if (!extract_positions(_polygons[i], positions))
			{
				errors.push_back(prefix + godot::String("positions manquantes ou invalides."));
				continue;
			}
			if (positions.size() < 3 || positions.size() > 32)
			{
				errors.push_back(prefix + godot::String("il faut entre 3 et 32 sommets."));
				continue;
			}
			bool finite = true;
			bool in_bounds = true;
			for (const Vector3 &p : positions)
			{
				finite = finite && std::isfinite(p.x) && std::isfinite(p.y) && std::isfinite(p.z);
				in_bounds = in_bounds && p.x >= -bound_tolerance && p.x <= 1.0f + bound_tolerance &&
							p.y >= -bound_tolerance && p.y <= 1.0f + bound_tolerance &&
							p.z >= -bound_tolerance && p.z <= 1.0f + bound_tolerance;
			}
			if (!finite)
			{
				errors.push_back(prefix + godot::String("sommets non finis."));
				continue;
			}
			if (!in_bounds)
			{
				errors.push_back(prefix + godot::String("sommets hors de la cellule unité [0,1]³."));
			}
			const Vector3 normal = polygon_normal(positions);
			double area = 0.0;
			for (std::size_t k = 1; k + 1 < positions.size(); ++k)
			{
				area += static_cast<double>((positions[k] - positions[0]).cross(positions[k + 1] - positions[0]).length()) * 0.5;
			}
			if (area < 1.0e-7)
			{
				errors.push_back(prefix + godot::String("face dégénérée."));
				continue;
			}
			bool convex = true;
			bool coplanar = true;
			const std::size_t count = positions.size();
			for (std::size_t k = 0; k < count; ++k)
			{
				const Vector3 &a = positions[k];
				const Vector3 &b = positions[(k + 1) % count];
				const Vector3 &c = positions[(k + 2) % count];
				if ((b - a).cross(c - b).dot(normal) < -1.0e-5f)
				{
					convex = false;
				}
				if (std::abs((a - positions[0]).dot(normal)) > 2.0e-3f)
				{
					coplanar = false;
				}
			}
			if (!convex)
			{
				errors.push_back(prefix + godot::String("polygone non convexe."));
			}
			if (!coplanar)
			{
				errors.push_back(prefix + godot::String("sommets non coplanaires."));
			}
		}
		return errors;
	}

	godot::Ref<godot::ArrayMesh> VoxelCollisionShape::build_preview_mesh() const
	{
		godot::Ref<godot::ArrayMesh> mesh;
		mesh.instantiate();
		const std::vector<CsgPolygon> polygons = _csg_polygons();
		if (polygons.empty())
		{
			return mesh;
		}
		std::vector<Vector3> vertices;
		std::vector<Vector3> normals;
		std::vector<int32_t> indices;
		for (const CsgPolygon &polygon : polygons)
		{
			if (polygon.vertices.size() < 3)
			{
				continue;
			}
			const int32_t base = static_cast<int32_t>(vertices.size());
			for (const CsgVertex &vertex : polygon.vertices)
			{
				vertices.push_back(vertex.position);
				normals.push_back(polygon.plane.normal);
			}
			for (std::size_t i = 1; i + 1 < polygon.vertices.size(); ++i)
			{
				indices.push_back(base);
				indices.push_back(base + static_cast<int32_t>(i + 1));
				indices.push_back(base + static_cast<int32_t>(i));
			}
		}
		if (vertices.empty())
		{
			return mesh;
		}
		godot::Array surface;
		surface.resize(godot::Mesh::ARRAY_MAX);
		surface[godot::Mesh::ARRAY_VERTEX] = to_packed(vertices);
		surface[godot::Mesh::ARRAY_NORMAL] = to_packed(normals);
		surface[godot::Mesh::ARRAY_INDEX] = to_packed_i32(indices);
		mesh->add_surface_from_arrays(godot::Mesh::PRIMITIVE_TRIANGLES, surface);
		godot::Ref<godot::StandardMaterial3D> material;
		material.instantiate();
		material->set_albedo(godot::Color(0.42f, 0.68f, 0.92f, 1.0f));
		material->set_roughness(0.8f);
		mesh->surface_set_material(0, material);
		return mesh;
	}

	godot::Vector3 VoxelCollisionShape::face_centroid(int index) const
	{
		std::vector<Vector3> positions;
		if (index < 0 || index >= _polygons.size() || !extract_positions(_polygons[index], positions) || positions.empty())
		{
			return {};
		}
		Vector3 centroid{};
		for (const Vector3 &p : positions)
		{
			centroid += p;
		}
		return centroid / static_cast<float>(positions.size());
	}

	godot::Vector3 VoxelCollisionShape::face_normal(int index) const
	{
		std::vector<Vector3> positions;
		if (index < 0 || index >= _polygons.size() || !extract_positions(_polygons[index], positions))
		{
			return {};
		}
		return polygon_normal(positions);
	}

	godot::String VoxelCollisionShape::push_pull_profile(const godot::PackedVector3Array &profile, const godot::Vector3 &normal, float depth)
	{
		if (profile.size() < 3)
		{
			return godot::String("Un polygone exige au moins 3 points.");
		}
		if (profile.size() > 64)
		{
			return godot::String("Un polygone ne peut pas dépasser 64 points.");
		}
		if (!std::isfinite(depth) || std::abs(depth) < 0.02f)
		{
			return godot::String("Profondeur trop faible (minimum 0.02).");
		}
		if (normal.length_squared() < 1.0e-8f || !std::isfinite(normal.x) || !std::isfinite(normal.y) || !std::isfinite(normal.z))
		{
			return godot::String("Normale de profil invalide.");
		}
		const Vector3 unit_normal = normal.normalized();
		std::vector<Vector3> points;
		points.reserve(static_cast<std::size_t>(profile.size()));
		const Vector3 origin = profile[0];
		for (int64_t i = 0; i < profile.size(); ++i)
		{
			const Vector3 p = profile[i];
			if (!std::isfinite(p.x) || !std::isfinite(p.y) || !std::isfinite(p.z))
			{
				return godot::String("Point non fini.");
			}
			if (std::abs((p - origin).dot(unit_normal)) > 2.0e-3f)
			{
				return godot::String("Le profil doit être coplanaire.");
			}
			points.push_back(p);
		}
		const std::vector<CsgPolygon> cutter = csg_make_profile_prism(points, unit_normal, depth, "");
		if (cutter.empty())
		{
			return godot::String("Profil invalide (polygone simple non dégénéré attendu).");
		}
		const std::vector<CsgPolygon> current = _csg_polygons();
		const std::vector<CsgPolygon> result = depth > 0.0f ? csg_union(current, cutter) : csg_subtract(current, cutter);
		if (result.empty())
		{
			return godot::String("L'opération supprimerait toute la matière de la forme.");
		}
		if (!csg_polygons_in_unit_cube(result, 1.0e-3f))
		{
			return godot::String("La géométrie doit rester dans la cellule unité [0,1]³.");
		}
		_set_csg_polygons(result);
		emit_changed();
		return {};
	}

	godot::String VoxelCollisionShape::add_box(const godot::Vector3 &minimum, const godot::Vector3 &maximum)
	{
		if (maximum.x - minimum.x <= 1.0e-4f || maximum.y - minimum.y <= 1.0e-4f || maximum.z - minimum.z <= 1.0e-4f)
		{
			return godot::String("Boîte invalide : les bornes maximales doivent dépasser les bornes minimales.");
		}
		const std::vector<CsgPolygon> current = _csg_polygons();
		const std::vector<CsgPolygon> box = csg_make_box(minimum, maximum);
		_set_csg_polygons(csg_union(current, box));
		emit_changed();
		return {};
	}

	godot::String VoxelCollisionShape::subtract_box(const godot::Vector3 &minimum, const godot::Vector3 &maximum)
	{
		if (maximum.x - minimum.x <= 1.0e-4f || maximum.y - minimum.y <= 1.0e-4f || maximum.z - minimum.z <= 1.0e-4f)
		{
			return godot::String("Boîte invalide : les bornes maximales doivent dépasser les bornes minimales.");
		}
		const std::vector<CsgPolygon> current = _csg_polygons();
		if (current.empty())
		{
			return godot::String("La forme est vide.");
		}
		const std::vector<CsgPolygon> box = csg_make_box(minimum, maximum);
		const std::vector<CsgPolygon> result = csg_subtract(current, box);
		if (result.empty())
		{
			return godot::String("La soustraction supprimerait toute la matière de la forme.");
		}
		_set_csg_polygons(result);
		emit_changed();
		return {};
	}

	godot::String VoxelCollisionShape::add_convex_prism(const godot::Vector3 &center, int sides, float radius, float height, float rotation_y_degrees)
	{
		if (sides < 3 || sides > 12)
		{
			return godot::String("Le prisme doit avoir entre 3 et 12 côtés.");
		}
		if (radius <= 1.0e-4f || height <= 1.0e-4f)
		{
			return godot::String("Rayon et hauteur du prisme doivent être strictement positifs.");
		}
		const float base_y = center.y - height * 0.5f;
		const float start = static_cast<float>(rotation_y_degrees * (std::numbers::pi / 180.0));
		std::vector<Vector3> profile;
		profile.reserve(static_cast<std::size_t>(sides));
		for (int i = 0; i < sides; ++i)
		{
			const float angle = start + static_cast<float>(i) * (2.0f * static_cast<float>(std::numbers::pi) / static_cast<float>(sides));
			profile.push_back(Vector3(center.x + std::cos(angle) * radius, base_y, center.z + std::sin(angle) * radius));
		}
		const std::vector<CsgPolygon> current = _csg_polygons();
		const std::vector<CsgPolygon> prism = csg_make_prism(profile, Vector3(0, 1, 0), height, "");
		_set_csg_polygons(csg_union(current, prism));
		emit_changed();
		return {};
	}

	bool VoxelCollisionShape::is_full_cube() const
	{
		return csg_is_full_unit_cube(_csg_polygons());
	}

	bool VoxelCollisionShape::point_inside(const godot::Vector3 &point) const
	{
		return csg_point_inside(_csg_polygons(), point);
	}

	std::vector<CsgPolygon> VoxelCollisionShape::csg_polygons() const
	{
		return _csg_polygons();
	}

	std::uint64_t collision_geometry_hash(const std::vector<CsgPolygon> &polygons)
	{
		std::uint64_t hash = 1469598103934665603ull;
		hash_mix(hash, static_cast<std::uint64_t>(polygons.size()));
		for (const CsgPolygon &polygon : polygons)
		{
			hash_mix(hash, static_cast<std::uint64_t>(polygon.vertices.size()));
			for (const CsgVertex &vertex : polygon.vertices)
			{
				hash_float(hash, vertex.position.x);
				hash_float(hash, vertex.position.y);
				hash_float(hash, vertex.position.z);
			}
		}
		return hash == 0 ? 1u : hash;
	}

	std::vector<CsgPolygon> orient_collision_polygons(const std::vector<CsgPolygon> &polygons, int turns, bool flipped)
	{
		turns = ((turns % 4) + 4) % 4;
		std::vector<CsgPolygon> result;
		result.reserve(polygons.size());
		for (const CsgPolygon &source : polygons)
		{
			CsgPolygon polygon = source;
			for (CsgVertex &vertex : polygon.vertices)
			{
				Vector3 p = vertex.position;
				for (int i = 0; i < turns; ++i)
				{
					const float x = p.x;
					p.x = p.z;
					p.z = 1.0f - x;
				}
				if (flipped)
				{
					p.y = 1.0f - p.y;
				}
				vertex.position = p;
			}
			if (flipped)
			{
				std::reverse(polygon.vertices.begin(), polygon.vertices.end());
			}
			polygon.plane.normal = csg_polygon_normal(polygon.vertices);
			polygon.plane.w = polygon.vertices.empty() ? 0.0f : polygon.plane.normal.dot(polygon.vertices[0].position);
			result.push_back(std::move(polygon));
		}
		return result;
	}

	int32_t CollisionSpec::shape_for_voxel(int32_t voxel_id) const noexcept
	{
		if (voxel_id <= 0)
		{
			return -1;
		}
		if (static_cast<std::size_t>(voxel_id) < voxel_shape_fast.size())
		{
			return voxel_shape_fast[static_cast<std::size_t>(voxel_id)];
		}
		const auto it = voxel_shape.find(voxel_id);
		return it == voxel_shape.end() ? -1 : it->second;
	}

	std::uint64_t CollisionSpec::cell_key(int32_t voxel_id, std::uint8_t orientation) const noexcept
	{
		const int32_t shape_index = shape_for_voxel(voxel_id);
		if (shape_index < 0 || static_cast<std::size_t>(shape_index) >= shapes.size())
		{
			return 0;
		}
		std::uint64_t hash = 1469598103934665603ull;
		hash_mix(hash, shapes[static_cast<std::size_t>(shape_index)].key_hash);
		hash_mix(hash, static_cast<std::uint64_t>(orientation & 7u));
		return hash == 0 ? 1u : hash;
	}

	std::uint64_t collision_chunk_signature(const Volume &volume, const CollisionSpec &spec)
	{
		// Fast non-cryptographic mix over collision-relevant cells only: empty cells are
		// skipped and each shape/orientation pair is looked up in the dense voxel cache.
		// The cell index is folded in so moving a voxel changes the signature.
		std::uint64_t hash = spec.version_hash ^ (static_cast<std::uint64_t>(static_cast<std::uint32_t>(volume.size.x)) << 1) ^
							 (static_cast<std::uint64_t>(static_cast<std::uint32_t>(volume.size.y)) << 17) ^
							 (static_cast<std::uint64_t>(static_cast<std::uint32_t>(volume.size.z)) << 33);
		const bool has_orientations = volume.orientations.size() == volume.ids.size();
		for (std::size_t i = 0; i < volume.ids.size(); ++i)
		{
			const int32_t id = volume.ids[i];
			if (id == 0)
			{
				continue;
			}
			const std::uint8_t orientation = has_orientations ? static_cast<std::uint8_t>(volume.orientations[i] & 7u) : 0u;
			const std::uint64_t cell_key = spec.cell_key(id, orientation);
			const std::uint64_t packed = (static_cast<std::uint64_t>(i) << 32) ^ cell_key;
			hash ^= packed + 0x9e3779b97f4a7c15ull + (hash << 6) + (hash >> 2);
		}
		return hash == 0 ? 1u : hash;
	}

	std::uint64_t collision_volume_signature(const Volume &volume, const CollisionSpec &spec, float voxel_size)
	{
		return collision_chunk_signature(volume, spec) ^ (static_cast<std::uint64_t>(std::bit_cast<std::uint32_t>(voxel_size)) << 32);
	}

	CollisionBuildResult build_chunk_collision(const Volume &volume, const CollisionSpec &spec, float voxel_size)
	{
		CollisionBuildResult result;
		const int dx = volume.size.x;
		const int dy = volume.size.y;
		const int dz = volume.size.z;
		if (dx <= 0 || dy <= 0 || dz <= 0)
		{
			return result;
		}
		const std::size_t count = static_cast<std::size_t>(dx) * static_cast<std::size_t>(dy) * static_cast<std::size_t>(dz);
		if (volume.ids.size() < count)
		{
			return result;
		}
		const auto cell_index = [&](int x, int y, int z) -> std::size_t {
			return static_cast<std::size_t>(x) + static_cast<std::size_t>(y) * static_cast<std::size_t>(dx) + static_cast<std::size_t>(z) * static_cast<std::size_t>(dx) * static_cast<std::size_t>(dy);
		};
		const auto orientation_at = [&](std::size_t index) -> std::uint8_t {
			return index < volume.orientations.size() ? static_cast<std::uint8_t>(volume.orientations[index] & 7u) : 0u;
		};

		// ---- Full-cube cells: 3D greedy box merging per (shape hash, orientation) ----
		std::map<std::uint64_t, std::vector<std::uint8_t>> box_groups;
		for (int z = 0; z < dz; ++z)
		{
			for (int y = 0; y < dy; ++y)
			{
				for (int x = 0; x < dx; ++x)
				{
					const std::size_t index = cell_index(x, y, z);
					const int32_t id = volume.ids[index];
					if (id == 0)
					{
						continue;
					}
					const int32_t shape_index = spec.shape_for_voxel(id);
					if (shape_index < 0 || static_cast<std::size_t>(shape_index) >= spec.shapes.size())
					{
						continue;
					}
					const CollisionShapeSpec &shape = spec.shapes[static_cast<std::size_t>(shape_index)];
					if (!shape.full_cube)
					{
						continue;
					}
					const std::uint8_t orientation = orientation_at(index);
					std::uint64_t key = 1469598103934665603ull;
					hash_mix(key, shape.key_hash);
					hash_mix(key, static_cast<std::uint64_t>(orientation));
					auto [it, inserted] = box_groups.try_emplace(key, std::vector<std::uint8_t>());
					if (inserted)
					{
						it->second.assign(count, 0);
					}
					it->second[index] = 1;
				}
			}
		}
		const std::size_t stride_y = static_cast<std::size_t>(dx);
		const std::size_t stride_z = static_cast<std::size_t>(dx) * static_cast<std::size_t>(dy);
		for (auto &[key, occupancy] : box_groups)
		{
			(void)key;
			std::vector<std::uint8_t> used(count, 0);
			const auto occupied = [&](int x, int y, int z) -> bool {
				if (x < 0 || x >= dx || y < 0 || y >= dy || z < 0 || z >= dz)
				{
					return false;
				}
				const std::size_t index = static_cast<std::size_t>(x) + static_cast<std::size_t>(y) * stride_y + static_cast<std::size_t>(z) * stride_z;
				return occupancy[index] != 0 && used[index] == 0;
			};
			for (int y = 0; y < dy; ++y)
			{
				for (int z = 0; z < dz; ++z)
				{
					for (int x = 0; x < dx; ++x)
					{
						if (!occupied(x, y, z))
						{
							continue;
						}
						int x1 = x;
						while (occupied(x1 + 1, y, z))
						{
							++x1;
						}
						int z1 = z;
						for (;;)
						{
							bool ok = z1 + 1 < dz;
							for (int xx = x; xx <= x1 && ok; ++xx)
							{
								ok = occupied(xx, y, z1 + 1);
							}
							if (!ok)
							{
								break;
							}
							++z1;
						}
						int y1 = y;
						for (;;)
						{
							bool ok = y1 + 1 < dy;
							for (int zz = z; zz <= z1 && ok; ++zz)
							{
								for (int xx = x; xx <= x1 && ok; ++xx)
								{
									ok = occupied(xx, y1 + 1, zz);
								}
							}
							if (!ok)
							{
								break;
							}
							++y1;
						}
						for (int yy = y; yy <= y1; ++yy)
						{
							for (int zz = z; zz <= z1; ++zz)
							{
								for (int xx = x; xx <= x1; ++xx)
								{
									used[static_cast<std::size_t>(xx) + static_cast<std::size_t>(yy) * stride_y + static_cast<std::size_t>(zz) * stride_z] = 1;
								}
							}
						}
						CollisionBox box;
						box.minimum = Vector3(static_cast<float>(x), static_cast<float>(y), static_cast<float>(z)) * voxel_size;
						box.maximum = Vector3(static_cast<float>(x1 + 1), static_cast<float>(y1 + 1), static_cast<float>(z1 + 1)) * voxel_size;
						result.boxes.push_back(box);
					}
				}
			}
		}

		// ---- Partial shapes: bake faces, skip internal contacts, greedy coplanar merging ----
		using BucketKey = std::tuple<int, int, std::uint64_t, int>; // direction, plane, shape hash, orientation
		std::map<BucketKey, std::vector<std::uint8_t>> buckets;
		const auto add_triangle = [&](const Vector3 &a, const Vector3 &b, const Vector3 &c) {
			result.concave_triangles.push_back(a);
			result.concave_triangles.push_back(b);
			result.concave_triangles.push_back(c);
		};
		for (int z = 0; z < dz; ++z)
		{
			for (int y = 0; y < dy; ++y)
			{
				for (int x = 0; x < dx; ++x)
				{
					const std::size_t index = cell_index(x, y, z);
					const int32_t id = volume.ids[index];
					if (id == 0)
					{
						continue;
					}
					const int32_t shape_index = spec.shape_for_voxel(id);
					if (shape_index < 0 || static_cast<std::size_t>(shape_index) >= spec.shapes.size())
					{
						continue;
					}
					const CollisionShapeSpec &shape = spec.shapes[static_cast<std::size_t>(shape_index)];
					if (shape.full_cube)
					{
						result.stats.naive_triangles += 12;
						continue;
					}
					const std::uint8_t orientation = orientation_at(index);
					const std::vector<std::vector<Vector3>> &faces = shape.faces[orientation & 7u];
					const Vector3 cell_offset(static_cast<float>(x), static_cast<float>(y), static_cast<float>(z));
					for (const std::vector<Vector3> &face : faces)
					{
						if (face.size() < 3)
						{
							continue;
						}
						const int face_triangles = static_cast<int>(face.size()) - 2;
						result.stats.naive_triangles += face_triangles;
						int boundary_direction = -1;
						if (is_full_unit_boundary_face(face, boundary_direction))
						{
							const DirectionInfo &direction_info_ref = direction_info(boundary_direction);
							const int nx = x + direction_info_ref.dx;
							const int ny = y + direction_info_ref.dy;
							const int nz = z + direction_info_ref.dz;
							bool hidden = false;
							if (nx >= 0 && nx < dx && ny >= 0 && ny < dy && nz >= 0 && nz < dz)
							{
								const std::size_t neighbour_index = cell_index(nx, ny, nz);
								const int32_t neighbour_id = volume.ids[neighbour_index];
								if (neighbour_id != 0)
								{
									const int32_t neighbour_shape_index = spec.shape_for_voxel(neighbour_id);
									if (neighbour_shape_index >= 0 && static_cast<std::size_t>(neighbour_shape_index) < spec.shapes.size())
									{
										const CollisionShapeSpec &neighbour_shape = spec.shapes[static_cast<std::size_t>(neighbour_shape_index)];
										const std::uint8_t neighbour_orientation = orientation_at(neighbour_index);
										hidden = shape_has_full_face(neighbour_shape, neighbour_orientation, opposite_dir(boundary_direction));
									}
								}
							}
							if (hidden)
							{
								continue;
							}
							const int axis = boundary_direction / 2;
							const bool positive = (boundary_direction & 1) == 0;
							const int plane_coord = positive ? (axis == 0 ? x : (axis == 1 ? y : z)) + 1 : (axis == 0 ? x : (axis == 1 ? y : z));
							int u = 0;
							int v = 0;
							int du = 1;
							int dv = 1;
							if (axis == 0)
							{
								u = y;
								v = z;
								du = dy;
								dv = dz;
							}
							else if (axis == 1)
							{
								u = x;
								v = z;
								du = dx;
								dv = dz;
							}
							else
							{
								u = x;
								v = y;
								du = dx;
								dv = dy;
							}
							BucketKey bucket_key{boundary_direction, plane_coord, shape.key_hash, static_cast<int>(orientation & 7u)};
							auto [it, inserted] = buckets.try_emplace(bucket_key, std::vector<std::uint8_t>());
							if (inserted)
							{
								it->second.assign(static_cast<std::size_t>(du) * static_cast<std::size_t>(dv), 0);
							}
							it->second[static_cast<std::size_t>(v) * static_cast<std::size_t>(du) + static_cast<std::size_t>(u)] = 1;
							continue;
						}
						const Vector3 normal = polygon_normal(face);
						for (std::size_t i = 1; i + 1 < face.size(); ++i)
						{
							const Vector3 a = (face[0] + cell_offset) * voxel_size;
							const Vector3 b = (face[i + 1] + cell_offset) * voxel_size;
							const Vector3 c = (face[i] + cell_offset) * voxel_size;
							add_triangle(a, b, c);
						}
						(void)normal;
					}
				}
			}
		}
		for (const auto &[bucket_key, occupancy] : buckets)
		{
			const auto [direction, plane_coord, shape_hash, orientation] = bucket_key;
			(void)shape_hash;
			(void)orientation;
			const int axis = direction / 2;
			const int du = axis == 0 ? dy : dx;
			const int dv = axis == 2 ? dy : dz;
			const std::vector<GreedyRect> rectangles = greedy_rectangles(occupancy, du, dv);
			for (const GreedyRect &rect : rectangles)
			{
				Vector3 corners[4];
				for (int corner = 0; corner < 4; ++corner)
				{
					corners[corner] = plane_rectangle_corner(direction, direction_info(direction).corners[corner], plane_coord, rect.u0, rect.u1, rect.v0, rect.v1) * voxel_size;
				}
				add_triangle(corners[0], corners[2], corners[1]);
				add_triangle(corners[0], corners[3], corners[2]);
			}
		}
		result.stats.boxes = static_cast<int>(result.boxes.size());
		result.stats.triangles = static_cast<int>(result.concave_triangles.size() / 3);
		result.stats.shapes = result.stats.boxes + (result.stats.triangles > 0 ? 1 : 0);
		return result;
	}
}
