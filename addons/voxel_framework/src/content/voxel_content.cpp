#include "voxel_content.hpp"

#include <algorithm>
#include <array>
#include <chrono>
#include <cmath>
#include <limits>
#include <map>
#include <memory>
#include <string>
#include <tuple>

#include <godot_cpp/classes/base_material3d.hpp>
#include <godot_cpp/classes/resource_loader.hpp>
#include <godot_cpp/classes/shader.hpp>
#include <godot_cpp/classes/shader_material.hpp>
#include <godot_cpp/variant/typed_array.hpp>
#include <godot_cpp/classes/material.hpp>
#include <godot_cpp/classes/mesh.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/packed_byte_array.hpp>
#include <godot_cpp/variant/utility_functions.hpp>

#include "voxel_mesher.hpp"

namespace vx
{
	namespace
	{
		Vector3 orient_rotate_y(Vector3 value, int turns, bool position)
		{
			for (int i = 0; i < turns; ++i)
			{
				const float x = value.x;
				value.x = value.z;
				value.z = position ? 1.0f - x : -x;
			}
			return value;
		}

		// Matches Sparkle's voxel shape orientation: turns around Y (0..3, clockwise)
		// followed by an optional vertical flip (y -> 1 - y), UVs preserved.
		std::vector<CsgPolygon> orient_shape_polygons(const std::vector<CsgPolygon> &polygons, int turns, bool flipped)
		{
			turns = ((turns % 4) + 4) % 4;
			std::vector<CsgPolygon> result;
			result.reserve(polygons.size());
			for (const CsgPolygon &source : polygons)
			{
				CsgPolygon polygon = source;
				for (CsgVertex &vertex : polygon.vertices)
				{
					Vector3 p = orient_rotate_y(vertex.position, turns, true);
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

		constexpr float kBoundaryTolerance = 1.0e-5f;

		// Sparkle's rule: a polygon is a boundary (outer) polygon when every vertex lies
		// on one of the six unit-cube planes. The face index follows the plane, not the
		// normal; occlusion filters facing normals separately.
		int boundary_direction_of(const std::vector<CsgVertex> &vertices)
		{
			static constexpr int positive_directions[3] = {DirPx, DirPy, DirPz};
			static constexpr int negative_directions[3] = {DirNx, DirNy, DirNz};
			for (int axis = 0; axis < 3; ++axis)
			{
				bool on_zero = true;
				bool on_one = true;
				for (const CsgVertex &vertex : vertices)
				{
					const float coordinate = axis == 0 ? vertex.position.x : (axis == 1 ? vertex.position.y : vertex.position.z);
					if (std::abs(coordinate) > kBoundaryTolerance)
					{
						on_zero = false;
					}
					if (std::abs(coordinate - 1.0f) > kBoundaryTolerance)
					{
						on_one = false;
					}
				}
				if (on_zero)
				{
					return negative_directions[axis];
				}
				if (on_one)
				{
					return positive_directions[axis];
				}
			}
			return -1;
		}

		struct BakedSlot
		{
			int start_col = 0;
			int start_row = 0;
			float span_w = 1.0f;
			float span_h = 1.0f;
			FlipbookData flipbook{};
		};

		int variant_to_int(const godot::Variant &value, int fallback = 0)
		{
			switch (value.get_type())
			{
			case godot::Variant::INT:
				return static_cast<int>(static_cast<int64_t>(value));
			case godot::Variant::FLOAT:
				return static_cast<int>(std::llround(static_cast<double>(value)));
			default:
				return fallback;
			}
		}

		Vector2i read_tile_span(const godot::Variant &value)
		{
			if (value.get_type() == godot::Variant::VECTOR2I)
			{
				return Vector2i(value);
			}
			if (value.get_type() == godot::Variant::PACKED_INT32_ARRAY)
			{
				const godot::PackedInt32Array array = value;
				if (array.size() >= 2)
				{
					return Vector2i(std::max(1, static_cast<int>(array[0])), std::max(1, static_cast<int>(array[1])));
				}
			}
			if (value.get_type() == godot::Variant::ARRAY)
			{
				const godot::Array array = value;
				if (array.size() >= 2)
				{
					return Vector2i(std::max(1, variant_to_int(array[0], 1)), std::max(1, variant_to_int(array[1], 1)));
				}
			}
			return Vector2i(1, 1);
		}

		BakedSlot make_baked_slot(const godot::Dictionary &slots, const godot::String &slot_name, int columns, int rows)
		{
			BakedSlot result;
			const int cols = std::max(1, columns);
			const int rws = std::max(1, rows);
			result.flipbook.start_tile = 0.0f;
			result.flipbook.frame_count = 1.0f;
			result.flipbook.frame_stride = 1.0f;
			result.flipbook.duration = 0.0f;
			if (!slots.has(slot_name))
			{
				return result;
			}
			const godot::Variant config_value = slots[slot_name];
			if (config_value.get_type() != godot::Variant::DICTIONARY)
			{
				return result;
			}
			const godot::Dictionary config = config_value;
			int tile = config.has("tile") ? variant_to_int(config["tile"], 0) : 0;
			tile = std::max(0, tile);
			Vector2i span(1, 1);
			if (config.has("tile_span"))
			{
				span = read_tile_span(config["tile_span"]);
			}
			const int col = tile % cols;
			const int row = std::max(0, std::min(rws - 1, tile / cols));
			result.start_col = col;
			result.start_row = row;
			result.span_w = static_cast<float>(span.x);
			result.span_h = static_cast<float>(span.y);
			result.flipbook.start_tile = static_cast<float>(tile);
			if (config.has("animation") && config["animation"].get_type() == godot::Variant::DICTIONARY)
			{
				const godot::Dictionary animation = config["animation"];
				const int frame_count = std::max(1, animation.has("frame_count") ? variant_to_int(animation["frame_count"], 1) : 1);
				const float frame_stride = static_cast<float>(std::max(1, animation.has("frame_stride") ? variant_to_int(animation["frame_stride"], span.x) : span.x));
				float duration = 0.0f;
				if (animation.has("duration_ms"))
				{
					const godot::Variant d = animation["duration_ms"];
					duration = static_cast<float>(d) / 1000.0f;
				}
				else if (animation.has("duration"))
				{
					duration = static_cast<float>(animation["duration"]);
				}
				result.flipbook.frame_count = static_cast<float>(frame_count);
				result.flipbook.frame_stride = frame_stride;
				result.flipbook.duration = std::max(0.0f, duration);
			}
			return result;
		}

		ShapeDefinition make_fallback_cube_shape()
		{
			ShapeDefinition fallback;
			fallback.id = 0;
			fallback.alpha_blend = false;
			OrientedShape cube;
			cube.is_full_cube = true;
			for (int direction = 0; direction < kDirectionCount; ++direction)
			{
				const DirectionInfo &info = direction_info(direction);
				ShapePolygon polygon;
				polygon.normal = info.normal;
				polygon.boundary = direction;
				polygon.vertices.reserve(4);
				for (int corner = 0; corner < 4; ++corner)
				{
					MeshVertex vertex;
					vertex.position = info.corners[static_cast<std::size_t>(corner)];
					vertex.normal = info.normal;
					vertex.uv = quad_uvs()[static_cast<std::size_t>(corner)];
					vertex.flipbook = FlipbookData{};
					polygon.vertices.push_back(vertex);
				}
				cube.outer[static_cast<std::size_t>(direction)].push_back(std::move(polygon));
				cube.has_outer[static_cast<std::size_t>(direction)] = true;
			}
			fallback.orientations.fill(cube);
			return fallback;
		}

		bool parse_volume_dict(const godot::Dictionary &data, Volume &volume)
		{
			if (!data.has("size") || !data.has("ids"))
			{
				return false;
			}
			const Vector3i size = data["size"];
			if (size.x < 0 || size.y < 0 || size.z < 0)
			{
				return false;
			}
			const std::size_t count = static_cast<std::size_t>(size.x) * static_cast<std::size_t>(size.y) * static_cast<std::size_t>(size.z);
			volume.allocate(size);
			const godot::Variant ids_value = data["ids"];
			if (ids_value.get_type() == godot::Variant::PACKED_INT32_ARRAY)
			{
				const godot::PackedInt32Array ids = ids_value;
				if (static_cast<std::size_t>(ids.size()) != count)
				{
					return false;
				}
				for (std::size_t i = 0; i < count; ++i)
				{
					volume.ids[i] = ids[static_cast<int64_t>(i)];
				}
			}
			else if (ids_value.get_type() == godot::Variant::ARRAY)
			{
				const godot::Array ids = ids_value;
				if (static_cast<std::size_t>(ids.size()) != count)
				{
					return false;
				}
				for (std::size_t i = 0; i < count; ++i)
				{
					volume.ids[i] = static_cast<int32_t>(static_cast<int64_t>(ids[static_cast<int64_t>(i)]));
				}
			}
			else
			{
				return false;
			}
			if (data.has("orientations"))
			{
				const godot::Variant orientations_value = data["orientations"];
				if (orientations_value.get_type() == godot::Variant::PACKED_BYTE_ARRAY)
				{
					const godot::PackedByteArray orientations = orientations_value;
					if (static_cast<std::size_t>(orientations.size()) == count)
					{
						for (std::size_t i = 0; i < count; ++i)
						{
							volume.orientations[i] = static_cast<std::uint8_t>(orientations[static_cast<int64_t>(i)] & 7u);
						}
					}
				}
				else if (orientations_value.get_type() == godot::Variant::PACKED_INT32_ARRAY)
				{
					const godot::PackedInt32Array orientations = orientations_value;
					if (static_cast<std::size_t>(orientations.size()) == count)
					{
						for (std::size_t i = 0; i < count; ++i)
						{
							volume.orientations[i] = static_cast<std::uint8_t>(orientations[static_cast<int64_t>(i)] & 7);
						}
					}
				}
				else if (orientations_value.get_type() == godot::Variant::ARRAY)
				{
					const godot::Array orientations = orientations_value;
					if (static_cast<std::size_t>(orientations.size()) == count)
					{
						for (std::size_t i = 0; i < count; ++i)
						{
							volume.orientations[i] = static_cast<std::uint8_t>(static_cast<int64_t>(orientations[static_cast<int64_t>(i)]) & 7);
						}
					}
				}
			}
			return true;
		}
	}

	namespace
	{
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

		godot::PackedVector2Array to_packed2(const std::vector<Vector2> &values)
		{
			godot::PackedVector2Array result;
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

		std::vector<Vector3> from_packed(const godot::PackedVector3Array &values)
		{
			std::vector<Vector3> result;
			result.reserve(static_cast<std::size_t>(values.size()));
			for (int64_t i = 0; i < values.size(); ++i)
			{
				result.push_back(values[i]);
			}
			return result;
		}


		godot::Dictionary make_polygon_dict(const godot::String &slot, const std::vector<Vector3> &positions, const std::vector<Vector2> &uvs)
		{
			godot::Dictionary dict;
			dict["slot"] = slot;
			dict["positions"] = to_packed(positions);
			dict["uvs"] = to_packed2(uvs);
			return dict;
		}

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
				positions = from_packed(godot::PackedVector3Array(values));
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

		godot::String extract_slot(const godot::Variant &entry)
		{
			if (entry.get_type() != godot::Variant::DICTIONARY)
			{
				return {};
			}
			const godot::Dictionary dict = entry;
			if (!dict.has("slot"))
			{
				return {};
			}
			return godot::String(dict["slot"]);
		}

		bool extract_uvs(const godot::Variant &entry, std::vector<Vector2> &uvs)
		{
			if (entry.get_type() != godot::Variant::DICTIONARY)
			{
				return false;
			}
			const godot::Dictionary dict = entry;
			if (!dict.has("uvs"))
			{
				return false;
			}
			const godot::Variant values = dict["uvs"];
			if (values.get_type() == godot::Variant::PACKED_VECTOR2_ARRAY)
			{
				const godot::PackedVector2Array array = values;
				uvs.clear();
				for (int64_t i = 0; i < array.size(); ++i)
				{
					uvs.push_back(array[i]);
				}
				return true;
			}
			if (values.get_type() == godot::Variant::ARRAY)
			{
				const godot::Array array = values;
				uvs.clear();
				uvs.reserve(static_cast<std::size_t>(array.size()));
				for (int64_t i = 0; i < array.size(); ++i)
				{
					const godot::Variant entry = array[i];
					if (entry.get_type() == godot::Variant::VECTOR2)
					{
						uvs.push_back(Vector2(entry));
					}
					else if (entry.get_type() == godot::Variant::ARRAY)
					{
						const godot::Array coordinates = entry;
						if (coordinates.size() < 2)
						{
							return false;
						}
						uvs.push_back(Vector2(static_cast<float>(coordinates[0]), static_cast<float>(coordinates[1])));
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

		bool array_contains(const godot::PackedStringArray &array, const godot::String &value)
		{
			for (int64_t i = 0; i < array.size(); ++i)
			{
				if (array[i] == value)
				{
					return true;
				}
			}
			return false;
		}

		struct FaceLayer
		{
			std::vector<Vector3> positions;
			std::vector<Vector2> uvs;
		};

		struct ShapeFaceRecord
		{
			FaceLayer outer;
			std::vector<FaceLayer> holes;
			std::string slot;
			std::string name;
		};

		bool extract_hole_layers(const godot::Variant &entry, std::vector<FaceLayer> &holes)
		{
			holes.clear();
			if (entry.get_type() != godot::Variant::DICTIONARY)
			{
				return false;
			}
			const godot::Dictionary dict = entry;
			if (!dict.has("holes"))
			{
				return true;
			}
			const godot::Variant raw = dict["holes"];
			if (raw.get_type() != godot::Variant::ARRAY)
			{
				return false;
			}
			const godot::Array array = raw;
			holes.reserve(static_cast<std::size_t>(array.size()));
			for (int64_t i = 0; i < array.size(); ++i)
			{
				if (array[i].get_type() != godot::Variant::DICTIONARY)
				{
					return false;
				}
				FaceLayer layer;
				if (!extract_positions(array[i], layer.positions) || layer.positions.size() < 3)
				{
					return false;
				}
				if (!extract_uvs(array[i], layer.uvs) || layer.uvs.size() != layer.positions.size())
				{
					layer.uvs.assign(layer.positions.size(), Vector2(0, 0));
				}
				holes.push_back(std::move(layer));
			}
			return true;
		}

		bool extract_face_layers(const godot::Variant &entry, FaceLayer &outer, std::vector<FaceLayer> &holes)
		{
			if (entry.get_type() != godot::Variant::DICTIONARY)
			{
				return false;
			}
			if (!extract_positions(entry, outer.positions))
			{
				return false;
			}
			if (!extract_uvs(entry, outer.uvs) || outer.uvs.size() != outer.positions.size())
			{
				outer.uvs.assign(outer.positions.size(), Vector2(0, 0));
			}
			return extract_hole_layers(entry, holes);
		}

		bool face_layer_triangles(
			const FaceLayer &outer,
			const std::vector<FaceLayer> &holes,
			const Vector3 &normal,
			std::vector<std::array<int32_t, 3>> &triangles)
		{
			triangles.clear();
			if (outer.positions.size() < 3)
			{
				return false;
			}
			if (holes.empty())
			{
				std::vector<CsgVertex> vertices;
				vertices.reserve(outer.positions.size());
				for (std::size_t i = 0; i < outer.positions.size(); ++i)
				{
					vertices.push_back({outer.positions[i], i < outer.uvs.size() ? outer.uvs[i] : Vector2(0, 0)});
				}
				return csg_polygon_triangulate_indices(vertices, normal, triangles);
			}
			std::vector<CsgVertex> flat;
			std::vector<int32_t> loop_sizes;
			flat.reserve(outer.positions.size() + 16);
			for (std::size_t i = 0; i < outer.positions.size(); ++i)
			{
				flat.push_back({outer.positions[i], i < outer.uvs.size() ? outer.uvs[i] : Vector2(0, 0)});
			}
			loop_sizes.push_back(static_cast<int32_t>(outer.positions.size()));
			for (const FaceLayer &hole : holes)
			{
				for (std::size_t i = 0; i < hole.positions.size(); ++i)
				{
					flat.push_back({hole.positions[i], i < hole.uvs.size() ? hole.uvs[i] : Vector2(0, 0)});
				}
				loop_sizes.push_back(static_cast<int32_t>(hole.positions.size()));
			}
			return csg_triangulate_face_with_holes(flat, loop_sizes, normal, triangles);
		}

		bool shape_plane_basis(const Vector3 &normal, Vector3 &u, Vector3 &v)
		{
			if (normal.length_squared() < 1.0e-12f)
			{
				return false;
			}
			const Vector3 n = normal.normalized();
			const Vector3 helper = std::abs(n.y) < 0.9f ? Vector3(0, 1, 0) : Vector3(1, 0, 0);
			u = helper.cross(n).normalized();
			v = n.cross(u);
			return true;
		}

		bool point_in_loop2(const Vector2 &p, const std::vector<Vector2> &poly)
		{
			bool inside = false;
			const std::size_t count = poly.size();
			std::size_t j = count - 1;
			for (std::size_t i = 0; i < count; ++i)
			{
				const Vector2 &a = poly[i];
				const Vector2 &b = poly[j];
				if (((a.y > p.y) != (b.y > p.y)) &&
					(p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x))
				{
					inside = !inside;
				}
				j = i;
			}
			return inside;
		}

		double loop_signed_area2(const std::vector<Vector2> &poly)
		{
			double area = 0.0;
			for (std::size_t i = 0; i < poly.size(); ++i)
			{
				const Vector2 &a = poly[i];
				const Vector2 &b = poly[(i + 1) % poly.size()];
				area += static_cast<double>(a.x) * static_cast<double>(b.y) - static_cast<double>(b.x) * static_cast<double>(a.y);
			}
			return area * 0.5;
		}

		// Merge coplanar connected CSG pieces (same plane, slot and optional name) into maximal
		// planar faces, reconstructing outer loops and holes from the boundary graph. This is
		// what turns a tube's split top pieces back into one top face with a hole. Groups whose
		// vertices carry conflicting UVs (or degenerate/ambiguous boundaries) are left split.
		std::vector<ShapeFaceRecord> merge_coplanar_csg_polygons(const std::vector<CsgPolygon> &polygons)
		{
			struct Group
			{
				Vector3 normal{0, 1, 0};
				float w = 0.0f;
				std::string slot;
				std::string name;
				std::vector<const CsgPolygon *> polygons;
			};
			std::vector<Group> groups;
			for (const CsgPolygon &polygon : polygons)
			{
				if (polygon.vertices.size() < 3)
				{
					continue;
				}
				const Vector3 n = polygon.plane.normal;
				if (n.length_squared() < 1.0e-12f)
				{
					continue;
				}
				bool placed = false;
				for (Group &group : groups)
				{
					if (group.slot == polygon.slot && group.name == polygon.name &&
						group.normal.dot(n) > 1.0f - 1.0e-4f &&
						std::abs(group.w - polygon.plane.w) < 1.0e-3f)
					{
						group.polygons.push_back(&polygon);
						placed = true;
						break;
					}
				}
				if (!placed)
				{
					Group group;
					group.normal = n;
					group.w = polygon.plane.w;
					group.slot = polygon.slot;
					group.name = polygon.name;
					group.polygons.push_back(&polygon);
					groups.push_back(std::move(group));
				}
			}
			std::vector<ShapeFaceRecord> faces;
			const auto append_original = [&](const Group &group) {
				for (const CsgPolygon *polygon : group.polygons)
				{
					ShapeFaceRecord face;
					face.slot = group.slot;
					face.name = group.name;
					face.outer.positions.reserve(polygon->vertices.size());
					face.outer.uvs.reserve(polygon->vertices.size());
					for (const CsgVertex &vertex : polygon->vertices)
					{
						face.outer.positions.push_back(vertex.position);
						face.outer.uvs.push_back(vertex.uv);
					}
					faces.push_back(std::move(face));
				}
			};
			for (const Group &group : groups)
			{
				if (group.polygons.size() == 1)
				{
					append_original(group);
					continue;
				}
				Vector3 plane_u;
				Vector3 plane_v;
				if (!shape_plane_basis(group.normal, plane_u, plane_v))
				{
					append_original(group);
					continue;
				}
				const Vector3 origin = group.polygons[0]->vertices[0].position;
				struct UniqueVertex
				{
					Vector3 p3;
					Vector2 p2;
					Vector2 uv;
				};
				std::vector<UniqueVertex> vertices;
				bool uv_conflict = false;
				bool group_ok = true;
				const auto add_vertex = [&](const CsgVertex &vertex) -> int {
					for (int i = 0; i < static_cast<int>(vertices.size()); ++i)
					{
						if ((vertices[static_cast<std::size_t>(i)].p3 - vertex.position).length_squared() < 2.0e-7f)
						{
							if (vertices[static_cast<std::size_t>(i)].uv.distance_to(vertex.uv) > 1.0e-3f)
							{
								uv_conflict = true;
							}
							return i;
						}
					}
					const Vector3 delta = vertex.position - origin;
					UniqueVertex entry;
					entry.p3 = vertex.position;
					entry.p2 = Vector2(delta.dot(plane_u), delta.dot(plane_v));
					entry.uv = vertex.uv;
					vertices.push_back(entry);
					return static_cast<int>(vertices.size()) - 1;
				};
				std::vector<std::vector<int>> polygon_ids;
				for (const CsgPolygon *polygon : group.polygons)
				{
					std::vector<int> ids;
					ids.reserve(polygon->vertices.size());
					for (const CsgVertex &vertex : polygon->vertices)
					{
						ids.push_back(add_vertex(vertex));
					}
					// Normalize each piece to CCW around the group normal.
					std::vector<Vector2> pts;
					pts.reserve(ids.size());
					for (int id : ids)
					{
						pts.push_back(vertices[static_cast<std::size_t>(id)].p2);
					}
					const double area = loop_signed_area2(pts);
					if (std::abs(area) < 1.0e-8)
					{
						group_ok = false;
						break;
					}
					if (area < 0.0)
					{
						std::reverse(ids.begin(), ids.end());
					}
					polygon_ids.push_back(std::move(ids));
				}
				if (!group_ok || uv_conflict)
				{
					append_original(group);
					continue;
				}
				// Split every polygon edge at all group vertices lying on it (T-junctions), then
				// cancel opposite directed sub-edges to keep only the union boundary.
				std::map<std::pair<int, int>, int> directed;
				for (const std::vector<int> &ids : polygon_ids)
				{
					const int count = static_cast<int>(ids.size());
					for (int k = 0; k < count && group_ok; ++k)
					{
						const int a = ids[static_cast<std::size_t>(k)];
						const int b = ids[static_cast<std::size_t>((k + 1) % count)];
						if (a == b)
						{
							continue;
						}
						const Vector2 pa = vertices[static_cast<std::size_t>(a)].p2;
						const Vector2 pb = vertices[static_cast<std::size_t>(b)].p2;
						const Vector2 ab = pb - pa;
						const float len2 = ab.dot(ab);
						if (len2 < 1.0e-12f)
						{
							group_ok = false;
							break;
						}
						std::vector<std::pair<float, int>> on_edge;
						on_edge.emplace_back(0.0f, a);
						on_edge.emplace_back(1.0f, b);
						for (int c = 0; c < static_cast<int>(vertices.size()); ++c)
						{
							if (c == a || c == b)
							{
								continue;
							}
							const Vector2 pc = vertices[static_cast<std::size_t>(c)].p2;
							const float t = (pc - pa).dot(ab) / len2;
							if (t <= 1.0e-5f || t >= 1.0f - 1.0e-5f)
							{
								continue;
							}
							const Vector2 on = pa + ab * t;
							if (on.distance_squared_to(pc) < 1.0e-8f)
							{
								on_edge.emplace_back(t, c);
							}
						}
						std::sort(on_edge.begin(), on_edge.end(), [](const auto &lhs, const auto &rhs) { return lhs.first < rhs.first; });
						for (std::size_t e = 0; e + 1 < on_edge.size(); ++e)
						{
							const int ca = on_edge[e].second;
							const int cb = on_edge[e + 1].second;
							if (ca != cb)
							{
								directed[{ca, cb}] += 1;
							}
						}
					}
				}
				if (!group_ok)
				{
					append_original(group);
					continue;
				}
				std::map<std::pair<int, int>, int> net;
				for (const auto &entry : directed)
				{
					if (entry.second == 0)
					{
						continue;
					}
					const int a = entry.first.first;
					const int b = entry.first.second;
					if (a < b)
					{
						net[{a, b}] += entry.second;
					}
					else
					{
						net[{b, a}] -= entry.second;
					}
				}
				struct BoundaryEdge
				{
					int from;
					int to;
					bool used = false;
				};
				std::vector<BoundaryEdge> edges;
				std::map<int, std::vector<int>> outgoing;
				for (const auto &entry : net)
				{
					const int value = entry.second;
					if (value == 0)
					{
						continue;
					}
					if (std::abs(value) != 1)
					{
						group_ok = false;
						break;
					}
					const int from = value > 0 ? entry.first.first : entry.first.second;
					const int to = value > 0 ? entry.first.second : entry.first.first;
					edges.push_back({from, to, false});
					outgoing[from].push_back(static_cast<int>(edges.size()) - 1);
				}
				if (!group_ok || edges.size() < 3)
				{
					append_original(group);
					continue;
				}
				const float two_pi = 6.28318530717958647692f;
				std::vector<std::vector<int>> raw_loops;
				for (std::size_t start = 0; start < edges.size() && group_ok; ++start)
				{
					if (edges[start].used)
					{
						continue;
					}
					std::vector<int> loop;
					const int start_from = edges[start].from;
					int prev = edges[start].from;
					int cur = edges[start].to;
					edges[start].used = true;
					loop.push_back(start_from);
					int guard = 0;
					while (cur != start_from)
					{
						loop.push_back(cur);
						const int index = cur;
						int chosen = -1;
						float best_delta = -1.0f;
						const Vector2 incoming = vertices[static_cast<std::size_t>(prev)].p2 - vertices[static_cast<std::size_t>(cur)].p2;
						for (int edge_index : outgoing[index])
						{
							if (edges[static_cast<std::size_t>(edge_index)].used)
							{
								continue;
							}
							const int next_v = edges[static_cast<std::size_t>(edge_index)].to;
							const Vector2 dir = vertices[static_cast<std::size_t>(next_v)].p2 - vertices[static_cast<std::size_t>(cur)].p2;
							float delta = std::atan2(incoming.x * dir.y - incoming.y * dir.x, incoming.x * dir.x + incoming.y * dir.y);
							if (delta < 0.0f)
							{
								delta += two_pi;
							}
							if (delta > best_delta)
							{
								best_delta = delta;
								chosen = edge_index;
							}
						}
						if (chosen < 0)
						{
							group_ok = false;
							break;
						}
						edges[static_cast<std::size_t>(chosen)].used = true;
						prev = cur;
						cur = edges[static_cast<std::size_t>(chosen)].to;
						if (++guard > static_cast<int>(edges.size()) + 4)
						{
							group_ok = false;
							break;
						}
					}
					if (!group_ok)
					{
						break;
					}
					raw_loops.push_back(std::move(loop));
				}
				if (!group_ok)
				{
					append_original(group);
					continue;
				}
				// Simplify collinear boundary vertices when their UV is linearly interpolated
				// (so a segmented cube wall becomes a clean quad again while custom UVs stay).
				for (std::vector<int> &loop : raw_loops)
				{
					bool removed = true;
					while (removed && loop.size() > 3)
					{
						removed = false;
						for (std::size_t i = 0; i < loop.size(); ++i)
						{
							const int ip = loop[(i + loop.size() - 1) % loop.size()];
							const int ic = loop[i];
							const int inx = loop[(i + 1) % loop.size()];
							const Vector2 p = vertices[static_cast<std::size_t>(ic)].p2 - vertices[static_cast<std::size_t>(ip)].p2;
							const Vector2 q = vertices[static_cast<std::size_t>(inx)].p2 - vertices[static_cast<std::size_t>(ic)].p2;
							const float cross = p.x * q.y - p.y * q.x;
							const float lp = p.length();
							const float lq = q.length();
							if (lp < 1.0e-7f || lq < 1.0e-7f)
							{
								loop.erase(loop.begin() + static_cast<std::ptrdiff_t>(i));
								removed = true;
								break;
							}
							const float scale = std::max(1.0f, lp * lq);
							if (std::abs(cross) > 1.0e-6f * scale || p.dot(q) <= 0.0f)
							{
								continue;
							}
							const float total = (vertices[static_cast<std::size_t>(inx)].p2 - vertices[static_cast<std::size_t>(ip)].p2).length();
							const float t = total > 1.0e-9f ? lp / total : 0.5f;
							const Vector2 expected = vertices[static_cast<std::size_t>(ip)].uv.lerp(vertices[static_cast<std::size_t>(inx)].uv, t);
							if (expected.distance_to(vertices[static_cast<std::size_t>(ic)].uv) < 1.0e-3f)
							{
								loop.erase(loop.begin() + static_cast<std::ptrdiff_t>(i));
								removed = true;
								break;
							}
						}
					}
				}
				struct LoopInfo
				{
					std::vector<int> ids;
					std::vector<Vector2> points;
					double area = 0.0;
					bool hole = false;
					int outer = -1;
				};
				std::vector<LoopInfo> loops;
				for (std::vector<int> &ids : raw_loops)
				{
					if (ids.size() < 3)
					{
						group_ok = false;
						break;
					}
					LoopInfo info;
					info.ids = std::move(ids);
					info.points.reserve(info.ids.size());
					for (int id : info.ids)
					{
						info.points.push_back(vertices[static_cast<std::size_t>(id)].p2);
					}
					info.area = loop_signed_area2(info.points);
					if (std::abs(info.area) < 1.0e-7)
					{
						group_ok = false;
						break;
					}
					info.hole = info.area < 0.0;
					loops.push_back(std::move(info));
				}
				if (!group_ok)
				{
					append_original(group);
					continue;
				}
				std::vector<int> outer_indices;
				for (int i = 0; i < static_cast<int>(loops.size()); ++i)
				{
					if (!loops[static_cast<std::size_t>(i)].hole)
					{
						outer_indices.push_back(i);
					}
				}
				if (outer_indices.empty())
				{
					append_original(group);
					continue;
				}
				for (int i = 0; i < static_cast<int>(loops.size()) && group_ok; ++i)
				{
					LoopInfo &loop = loops[static_cast<std::size_t>(i)];
					if (!loop.hole)
					{
						continue;
					}
					int best_outer = -1;
					double best_area = 1.0e30;
					for (int oi : outer_indices)
					{
						const LoopInfo &outer = loops[static_cast<std::size_t>(oi)];
						if (outer.area >= best_area)
						{
							continue;
						}
						if (point_in_loop2(loop.points[0], outer.points))
						{
							best_area = outer.area;
							best_outer = oi;
						}
					}
					if (best_outer < 0)
					{
						group_ok = false;
						break;
					}
					loop.outer = best_outer;
				}
				if (!group_ok)
				{
					append_original(group);
					continue;
				}
				for (int oi : outer_indices)
				{
					const LoopInfo &outer = loops[static_cast<std::size_t>(oi)];
					ShapeFaceRecord face;
					face.slot = group.slot;
					face.name = group.name;
					for (int id : outer.ids)
					{
						face.outer.positions.push_back(vertices[static_cast<std::size_t>(id)].p3);
						face.outer.uvs.push_back(vertices[static_cast<std::size_t>(id)].uv);
					}
					for (int hi = 0; hi < static_cast<int>(loops.size()); ++hi)
					{
						const LoopInfo &hole = loops[static_cast<std::size_t>(hi)];
						if (!hole.hole || hole.outer != oi)
						{
							continue;
						}
						FaceLayer layer;
						for (int id : hole.ids)
						{
							layer.positions.push_back(vertices[static_cast<std::size_t>(id)].p3);
							layer.uvs.push_back(vertices[static_cast<std::size_t>(id)].uv);
						}
						face.holes.push_back(std::move(layer));
					}
					faces.push_back(std::move(face));
				}
			}
			return faces;
		}

	}

	// ==================================================================
	// VoxelShape
	// ==================================================================

	void VoxelShape::_bind_methods()
	{
		godot::ClassDB::bind_method(godot::D_METHOD("set_slots", "slots"), &VoxelShape::set_slots);
		godot::ClassDB::bind_method(godot::D_METHOD("get_slots"), &VoxelShape::get_slots);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::PACKED_STRING_ARRAY, "slots"), "set_slots", "get_slots");

		godot::ClassDB::bind_method(godot::D_METHOD("set_polygons", "polygons"), &VoxelShape::set_polygons);
		godot::ClassDB::bind_method(godot::D_METHOD("get_polygons"), &VoxelShape::get_polygons);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::ARRAY, "polygons"), "set_polygons", "get_polygons");

		godot::ClassDB::bind_method(godot::D_METHOD("clear"), &VoxelShape::clear);
		godot::ClassDB::bind_method(godot::D_METHOD("make_box", "size"), &VoxelShape::make_box, DEFVAL(1.0f));
		godot::ClassDB::bind_method(godot::D_METHOD("polygon_count"), &VoxelShape::polygon_count);
		godot::ClassDB::bind_method(godot::D_METHOD("get_polygon", "index"), &VoxelShape::get_polygon);
		godot::ClassDB::bind_method(godot::D_METHOD("get_face_name", "index"), &VoxelShape::get_face_name);
		godot::ClassDB::bind_method(godot::D_METHOD("set_face_name", "index", "name"), &VoxelShape::set_face_name);
		godot::ClassDB::bind_method(godot::D_METHOD("set_face_slot", "index", "slot"), &VoxelShape::set_face_slot);
		godot::ClassDB::bind_method(godot::D_METHOD("set_face_uv", "index", "vertex_index", "uv"), &VoxelShape::set_face_uv);
		godot::ClassDB::bind_method(godot::D_METHOD("get_face_triangles", "index"), &VoxelShape::get_face_triangles);
		godot::ClassDB::bind_method(godot::D_METHOD("get_shape_data"), &VoxelShape::get_shape_data);
		godot::ClassDB::bind_method(godot::D_METHOD("set_shape_data", "data"), &VoxelShape::set_shape_data);
		godot::ClassDB::bind_method(godot::D_METHOD("validate"), &VoxelShape::validate);
		godot::ClassDB::bind_method(godot::D_METHOD("build_preview_mesh"), &VoxelShape::build_preview_mesh);
		godot::ClassDB::bind_method(godot::D_METHOD("face_centroid", "index"), &VoxelShape::face_centroid);
		godot::ClassDB::bind_method(godot::D_METHOD("face_normal", "index"), &VoxelShape::face_normal);
		godot::ClassDB::bind_method(godot::D_METHOD("push_pull_profile", "profile", "normal", "depth", "slot"), &VoxelShape::push_pull_profile);
		godot::ClassDB::bind_method(godot::D_METHOD("push_pull_profile_with_holes", "profile", "holes", "normal", "depth", "slot"), &VoxelShape::push_pull_profile_with_holes);
		godot::ClassDB::bind_method(godot::D_METHOD("add_box", "minimum", "maximum"), &VoxelShape::add_box);
		godot::ClassDB::bind_method(godot::D_METHOD("subtract_box", "minimum", "maximum"), &VoxelShape::subtract_box);
		godot::ClassDB::bind_method(godot::D_METHOD("is_full_cube"), &VoxelShape::is_full_cube);
		godot::ClassDB::bind_method(godot::D_METHOD("point_inside", "point"), &VoxelShape::point_inside);
		godot::ClassDB::bind_method(godot::D_METHOD("get_shells"), &VoxelShape::get_shells);
		godot::ClassDB::bind_method(godot::D_METHOD("get_mesh_info"), &VoxelShape::get_mesh_info);
	}

	void VoxelShape::set_slots(const godot::PackedStringArray &slots)
	{
		_slots = slots;
		emit_changed();
	}

	godot::PackedStringArray VoxelShape::get_slots() const
	{
		return _slots;
	}

	void VoxelShape::set_polygons(const godot::Array &polygons)
	{
		_polygons = polygons;
		emit_changed();
	}

	godot::Array VoxelShape::get_polygons() const
	{
		return _polygons;
	}

	void VoxelShape::clear()
	{
		_slots.clear();
		_polygons.clear();
		emit_changed();
	}

	std::vector<CsgPolygon> VoxelShape::_csg_polygons() const
	{
		std::vector<CsgPolygon> result;
		result.reserve(static_cast<std::size_t>(_polygons.size()));
		for (int64_t i = 0; i < _polygons.size(); ++i)
		{
			FaceLayer outer;
			std::vector<FaceLayer> holes;
			if (!extract_face_layers(_polygons[i], outer, holes) || outer.positions.size() < 3)
			{
				continue;
			}
			const Vector3 normal = polygon_normal(outer.positions);
			std::string slot_name;
			std::string face_name;
			if (_polygons[i].get_type() == godot::Variant::DICTIONARY)
			{
				const godot::Dictionary dict = _polygons[i];
				slot_name = std::string(extract_slot(_polygons[i]).utf8().get_data());
				if (dict.has("name") && dict["name"].get_type() == godot::Variant::STRING)
				{
					face_name = std::string(godot::String(dict["name"]).utf8().get_data());
				}
			}
			else
			{
				slot_name = std::string(extract_slot(_polygons[i]).utf8().get_data());
			}
			if (holes.empty())
			{
				CsgPolygon polygon;
				polygon.slot = slot_name;
				polygon.name = face_name;
				polygon.vertices.reserve(outer.positions.size());
				for (std::size_t k = 0; k < outer.positions.size(); ++k)
				{
					polygon.vertices.push_back({outer.positions[k], k < outer.uvs.size() ? outer.uvs[k] : Vector2(0, 0)});
				}
				polygon.plane.normal = csg_polygon_normal(polygon.vertices);
				polygon.plane.w = polygon.plane.normal.dot(polygon.vertices[0].position);
				if (polygon.vertices.size() > 3 && !csg_polygon_is_convex(polygon.vertices, polygon.plane.normal))
				{
					for (CsgPolygon &piece : csg_triangulate_concave_polygon(polygon))
					{
						result.push_back(std::move(piece));
					}
				}
				else
				{
					result.push_back(std::move(polygon));
				}
				continue;
			}
			std::vector<std::array<int32_t, 3>> triangles;
			if (!face_layer_triangles(outer, holes, normal, triangles))
			{
				continue;
			}
			std::vector<CsgVertex> flat;
			flat.reserve(outer.positions.size() + 32);
			for (std::size_t k = 0; k < outer.positions.size(); ++k)
			{
				flat.push_back({outer.positions[k], k < outer.uvs.size() ? outer.uvs[k] : Vector2(0, 0)});
			}
			for (const FaceLayer &hole : holes)
			{
				for (std::size_t k = 0; k < hole.positions.size(); ++k)
				{
					flat.push_back({hole.positions[k], k < hole.uvs.size() ? hole.uvs[k] : Vector2(0, 0)});
				}
			}
			const float plane_w = normal.dot(outer.positions[0]);
			for (const std::array<int32_t, 3> &tri : triangles)
			{
				CsgPolygon piece;
				piece.slot = slot_name;
				piece.name = face_name;
				piece.plane.normal = normal;
				piece.plane.w = plane_w;
				piece.vertices.reserve(3);
				for (int32_t corner = 0; corner < 3; ++corner)
				{
					const int32_t src = tri[static_cast<std::size_t>(corner)];
					if (src < 0 || src >= static_cast<int32_t>(flat.size()))
					{
						continue;
					}
					piece.vertices.push_back(flat[static_cast<std::size_t>(src)]);
				}
				if (piece.vertices.size() == 3)
				{
					result.push_back(std::move(piece));
				}
			}
		}
		return result;
	}

	void VoxelShape::_register_slots(const std::vector<CsgPolygon> &polygons)
	{
		for (const CsgPolygon &polygon : polygons)
		{
			const godot::String slot(polygon.slot.c_str());
			if (!array_contains(_slots, slot))
			{
				_slots.push_back(slot);
			}
		}
	}

	void VoxelShape::_set_csg_polygons(const std::vector<CsgPolygon> &polygons)
	{
		_polygons.clear();
		const std::vector<ShapeFaceRecord> faces = merge_coplanar_csg_polygons(polygons);
		_polygons.resize(static_cast<int64_t>(faces.size()));
		for (std::size_t i = 0; i < faces.size(); ++i)
		{
			const ShapeFaceRecord &face = faces[i];
			godot::Dictionary dict = make_polygon_dict(godot::String(face.slot.c_str()), face.outer.positions, face.outer.uvs);
			if (!face.name.empty())
			{
				dict["name"] = godot::String(face.name.c_str());
			}
			if (!face.holes.empty())
			{
				godot::Array hole_array;
				for (const FaceLayer &hole : face.holes)
				{
					godot::Dictionary hole_dict;
					hole_dict["positions"] = to_packed(hole.positions);
					hole_dict["uvs"] = to_packed2(hole.uvs);
					hole_array.push_back(hole_dict);
				}
				dict["holes"] = hole_array;
			}
			_polygons[static_cast<int64_t>(i)] = dict;
		}
	}

	void VoxelShape::make_box(float size)
	{
		const float extent = std::max(0.05f, size);
		_slots = godot::PackedStringArray();
		_slots.push_back("bottom");
		_slots.push_back("side");
		_slots.push_back("top");
		_set_csg_polygons(csg_make_box({0.0f, 0.0f, 0.0f}, {extent, extent, extent}, "side", "top", "bottom"));
		emit_changed();
	}

	int VoxelShape::polygon_count() const
	{
		return static_cast<int>(_polygons.size());
	}

	std::vector<Vector3> VoxelShape::polygon_positions(int index) const
	{
		std::vector<Vector3> positions;
		if (index < 0 || index >= _polygons.size())
		{
			return positions;
		}
		extract_positions(_polygons[index], positions);
		return positions;
	}

	godot::String VoxelShape::polygon_slot(int index) const
	{
		if (index < 0 || index >= _polygons.size())
		{
			return {};
		}
		return extract_slot(_polygons[index]);
	}

	std::vector<CsgPolygon> VoxelShape::csg_polygons() const
	{
		return _csg_polygons();
	}

	godot::Dictionary VoxelShape::get_polygon(int index) const
	{
		if (index < 0 || index >= _polygons.size())
		{
			return {};
		}
		std::vector<Vector3> positions;
		std::vector<Vector2> uvs;
		if (!extract_positions(_polygons[index], positions))
		{
			return {};
		}
		extract_uvs(_polygons[index], uvs);
		if (uvs.size() != positions.size())
		{
			uvs.assign(positions.size(), Vector2(0, 0));
		}
		FaceLayer outer;
		std::vector<FaceLayer> holes;
		if (!extract_face_layers(_polygons[index], outer, holes))
		{
			std::vector<Vector3> outer_positions;
			std::vector<Vector2> outer_uvs;
			if (!extract_positions(_polygons[index], outer_positions))
			{
				return {};
			}
			extract_uvs(_polygons[index], outer_uvs);
			if (outer_uvs.size() != outer_positions.size())
			{
				outer_uvs.assign(outer_positions.size(), Vector2(0, 0));
			}
			outer.positions = std::move(outer_positions);
			outer.uvs = std::move(outer_uvs);
			holes.clear();
		}
		godot::Dictionary polygon = make_polygon_dict(extract_slot(_polygons[index]), outer.positions, outer.uvs);
		if (_polygons[index].get_type() == godot::Variant::DICTIONARY)
		{
			const godot::Dictionary source = _polygons[index];
			if (source.has("name") && source["name"].get_type() == godot::Variant::STRING)
			{
				polygon["name"] = source["name"];
			}
		}
		if (!holes.empty())
		{
			godot::Array hole_array;
			for (const FaceLayer &hole : holes)
			{
				godot::Dictionary hole_dict;
				hole_dict["positions"] = to_packed(hole.positions);
				hole_dict["uvs"] = to_packed2(hole.uvs);
				hole_array.push_back(hole_dict);
			}
			polygon["holes"] = hole_array;
		}
		return polygon;
	}

	godot::String VoxelShape::get_face_name(int index) const
	{
		if (index < 0 || index >= _polygons.size() || _polygons[index].get_type() != godot::Variant::DICTIONARY)
		{
			return {};
		}
		const godot::Dictionary dict = _polygons[index];
		if (dict.has("name") && dict["name"].get_type() == godot::Variant::STRING)
		{
			return dict["name"];
		}
		return {};
	}

	godot::String VoxelShape::set_face_name(int index, const godot::String &name)
	{
		if (index < 0 || index >= _polygons.size() || _polygons[index].get_type() != godot::Variant::DICTIONARY)
		{
			return godot::String("Face invalide.");
		}
		godot::Dictionary dict = _polygons[index];
		const godot::String trimmed = name.strip_edges();
		if (trimmed.is_empty())
		{
			dict.erase("name");
		}
		else
		{
			dict["name"] = trimmed;
		}
		_polygons[index] = dict;
		emit_changed();
		return {};
	}

	godot::String VoxelShape::set_face_slot(int index, const godot::String &slot)
	{
		if (index < 0 || index >= _polygons.size() || _polygons[index].get_type() != godot::Variant::DICTIONARY)
		{
			return godot::String("Face invalide.");
		}
		const godot::String trimmed = slot.strip_edges();
		if (trimmed.is_empty())
		{
			return godot::String("Le slot ne peut pas être vide.");
		}
		const godot::String old_slot = extract_slot(_polygons[index]);
		if (old_slot == trimmed)
		{
			return {};
		}
		godot::Dictionary dict = _polygons[index];
		dict["slot"] = trimmed;
		_polygons[index] = dict;
		bool old_used = false;
		for (int64_t i = 0; i < _polygons.size(); ++i)
		{
			if (i != index && _polygons[i].get_type() == godot::Variant::DICTIONARY && extract_slot(_polygons[i]) == old_slot)
			{
				old_used = true;
				break;
			}
		}
		const bool new_exists = array_contains(_slots, trimmed);
		godot::PackedStringArray updated;
		if (old_used)
		{
			updated = _slots;
			if (!new_exists)
			{
				updated.push_back(trimmed);
			}
		}
		else
		{
			bool inserted = false;
			for (int64_t i = 0; i < _slots.size(); ++i)
			{
				const godot::String entry = _slots[i];
				if (entry == old_slot)
				{
					if (!new_exists)
					{
						updated.push_back(trimmed);
						inserted = true;
					}
				}
				else if (entry == trimmed)
				{
					if (!inserted || !new_exists)
					{
						updated.push_back(entry);
					}
				}
				else
				{
					updated.push_back(entry);
				}
			}
			if (!new_exists && !inserted)
			{
				updated.push_back(trimmed);
			}
		}
		_slots = updated;
		emit_changed();
		return {};
	}

	godot::String VoxelShape::set_face_uv(int index, int vertex_index, const godot::Vector2 &uv)
	{
		if (index < 0 || index >= _polygons.size() || _polygons[index].get_type() != godot::Variant::DICTIONARY)
		{
			return godot::String("Face invalide.");
		}
		FaceLayer outer;
		std::vector<FaceLayer> holes;
		if (!extract_face_layers(_polygons[index], outer, holes))
		{
			return godot::String("Face invalide.");
		}
		int total = static_cast<int>(outer.positions.size());
		for (const FaceLayer &hole : holes)
		{
			total += static_cast<int>(hole.positions.size());
		}
		if (vertex_index < 0 || vertex_index >= total)
		{
			return godot::String("Sommet invalide.");
		}
		if (!std::isfinite(uv.x) || !std::isfinite(uv.y) || uv.x < -1.0e-5f || uv.x > 1.0f + 1.0e-5f || uv.y < -1.0e-5f || uv.y > 1.0f + 1.0e-5f)
		{
			return godot::String("Les UV doivent rester dans [0,1].");
		}
		const Vector2 clamped(std::clamp(uv.x, 0.0f, 1.0f), std::clamp(uv.y, 0.0f, 1.0f));
		godot::Dictionary dict = _polygons[index];
		const int outer_count = static_cast<int>(outer.positions.size());
		if (vertex_index < outer_count)
		{
			if (static_cast<std::size_t>(vertex_index) >= outer.uvs.size())
			{
				return godot::String("Sommet invalide.");
			}
			outer.uvs[static_cast<std::size_t>(vertex_index)] = clamped;
			dict["uvs"] = to_packed2(outer.uvs);
		}
		else
		{
			int local = vertex_index - outer_count;
			int hole_index = -1;
			for (int hi = 0; hi < static_cast<int>(holes.size()); ++hi)
			{
				const int count = static_cast<int>(holes[static_cast<std::size_t>(hi)].positions.size());
				if (local < count)
				{
					hole_index = hi;
					break;
				}
				local -= count;
			}
			if (hole_index < 0 || local < 0 || static_cast<std::size_t>(local) >= holes[static_cast<std::size_t>(hole_index)].uvs.size())
			{
				return godot::String("Sommet invalide.");
			}
			holes[static_cast<std::size_t>(hole_index)].uvs[static_cast<std::size_t>(local)] = clamped;
			if (!dict.has("holes") || dict["holes"].get_type() != godot::Variant::ARRAY)
			{
				return godot::String("Face invalide.");
			}
			godot::Array hole_array = dict["holes"];
			if (hole_index >= hole_array.size() || hole_array[hole_index].get_type() != godot::Variant::DICTIONARY)
			{
				return godot::String("Face invalide.");
			}
			godot::Dictionary hole_dict = hole_array[hole_index];
			hole_dict["uvs"] = to_packed2(holes[static_cast<std::size_t>(hole_index)].uvs);
			hole_array[hole_index] = hole_dict;
			dict["holes"] = hole_array;
		}
		_polygons[index] = dict;
		emit_changed();
		return {};
	}

	godot::PackedInt32Array VoxelShape::get_face_triangles(int index) const
	{
		godot::PackedInt32Array result;
		if (index < 0 || index >= _polygons.size())
		{
			return result;
		}
		FaceLayer outer;
		std::vector<FaceLayer> holes;
		if (!extract_face_layers(_polygons[index], outer, holes) || outer.positions.size() < 3)
		{
			return result;
		}
		const Vector3 normal = polygon_normal(outer.positions);
		std::vector<std::array<int32_t, 3>> triangles;
		if (!face_layer_triangles(outer, holes, normal, triangles))
		{
			return result;
		}
		result.resize(static_cast<int64_t>(triangles.size() * 3));
		for (std::size_t i = 0; i < triangles.size(); ++i)
		{
			result[static_cast<int64_t>(i * 3 + 0)] = triangles[i][0];
			result[static_cast<int64_t>(i * 3 + 1)] = triangles[i][1];
			result[static_cast<int64_t>(i * 3 + 2)] = triangles[i][2];
		}
		return result;
	}

	godot::Dictionary VoxelShape::get_shape_data() const
	{
		godot::Dictionary data;
		data["slots"] = _slots;
		data["polygons"] = _polygons.duplicate(true);
		return data;
	}

	void VoxelShape::set_shape_data(const godot::Dictionary &data)
	{
		if (data.has("slots"))
		{
			_slots = godot::PackedStringArray(data["slots"]);
		}
		if (data.has("polygons"))
		{
			const godot::Array incoming = data["polygons"];
			_polygons = incoming.duplicate(true);
		}
		emit_changed();
	}

	godot::Array VoxelShape::validate() const
	{
		godot::Array errors;
		if (_slots.is_empty())
		{
			errors.push_back(godot::String("La forme ne déclare aucun slot."));
		}
		if (_polygons.is_empty())
		{
			errors.push_back(godot::String("La forme ne contient aucune face."));
			return errors;
		}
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
			const godot::String slot = extract_slot(_polygons[i]);
			if (slot.is_empty() || !array_contains(_slots, slot))
			{
				errors.push_back(prefix + godot::String("slot inconnu (« ") + slot + godot::String(" »)."));
			}
			const auto check_layer_uvs = [&](const godot::Variant &entry, std::size_t count, const godot::String &label) {
				std::vector<Vector2> layer_uvs;
				if (!extract_uvs(entry, layer_uvs) || layer_uvs.size() != count)
				{
					errors.push_back(prefix + label + godot::String("le nombre d'UV doit correspondre au nombre de sommets."));
					return;
				}
				for (const Vector2 &uv : layer_uvs)
				{
					if (!std::isfinite(uv.x) || !std::isfinite(uv.y) || uv.x < -1.0e-4f || uv.x > 1.0e-4f + 1.0f || uv.y < -1.0e-4f || uv.y > 1.0e-4f + 1.0f)
					{
						errors.push_back(prefix + label + godot::String("les UV doivent rester dans [0,1]."));
						return;
					}
				}
			};
			check_layer_uvs(_polygons[i], positions.size(), godot::String());
			bool finite = true;
			for (const Vector3 &p : positions)
			{
				finite = finite && std::isfinite(p.x) && std::isfinite(p.y) && std::isfinite(p.z);
			}
			if (!finite)
			{
				errors.push_back(prefix + godot::String("sommets non finis."));
				continue;
			}
			const Vector3 normal = polygon_normal(positions);
			bool coplanar = true;
			const std::size_t count = positions.size();
			for (std::size_t k = 0; k < count; ++k)
			{
				const Vector3 &a = positions[k];
				if (std::abs((a - positions[0]).dot(normal)) > 2.0e-3f)
				{
					coplanar = false;
				}
			}
			const bool outer_simple = csg_profile_is_valid(positions, normal);
			if (!outer_simple)
			{
				errors.push_back(prefix + godot::String("polygone invalide (auto-intersection ou dégénéré)."));
			}
			if (!coplanar)
			{
				errors.push_back(prefix + godot::String("sommets non coplanaires."));
			}
			std::vector<std::vector<Vector3>> hole_positions;
			bool holes_ok = true;
			if (_polygons[i].get_type() == godot::Variant::DICTIONARY)
			{
				const godot::Dictionary dict = _polygons[i];
				if (dict.has("holes"))
				{
					const godot::Variant raw_holes = dict["holes"];
					if (raw_holes.get_type() != godot::Variant::ARRAY)
					{
						errors.push_back(prefix + godot::String("trous invalides."));
						holes_ok = false;
					}
					else
					{
						const godot::Array hole_array = raw_holes;
						if (hole_array.size() > 8)
						{
							errors.push_back(prefix + godot::String("trop de trous (8 maximum)."));
							holes_ok = false;
						}
						for (int64_t hi = 0; hi < hole_array.size(); ++hi)
						{
							const godot::String hole_prefix = godot::String("trou ") + godot::String::num_int64(hi + 1) + godot::String(" : ");
							if (hole_array[hi].get_type() != godot::Variant::DICTIONARY)
							{
								errors.push_back(prefix + hole_prefix + godot::String("positions manquantes ou invalides."));
								holes_ok = false;
								continue;
							}
							std::vector<Vector3> hp;
							if (!extract_positions(hole_array[hi], hp) || hp.size() < 3 || hp.size() > 32)
							{
								errors.push_back(prefix + hole_prefix + godot::String("il faut entre 3 et 32 sommets."));
								holes_ok = false;
								continue;
							}
							check_layer_uvs(hole_array[hi], hp.size(), hole_prefix);
							bool hole_finite = true;
							bool hole_coplanar = true;
							for (const Vector3 &p : hp)
							{
								hole_finite = hole_finite && std::isfinite(p.x) && std::isfinite(p.y) && std::isfinite(p.z);
								if (std::abs((p - positions[0]).dot(normal)) > 2.0e-3f)
								{
									hole_coplanar = false;
								}
							}
							if (!hole_finite)
							{
								errors.push_back(prefix + hole_prefix + godot::String("sommets non finis."));
								holes_ok = false;
								continue;
							}
							if (!hole_coplanar)
							{
								errors.push_back(prefix + hole_prefix + godot::String("sommets non coplanaires."));
								holes_ok = false;
							}
							if (!csg_profile_is_valid(hp, normal))
							{
								errors.push_back(prefix + hole_prefix + godot::String("polygone invalide (auto-intersection ou dégénéré)."));
								holes_ok = false;
							}
							hole_positions.push_back(std::move(hp));
						}
					}
				}
			}
			if (outer_simple && coplanar && holes_ok && !hole_positions.empty())
			{
				if (!csg_face_with_holes_is_valid(positions, hole_positions, normal))
				{
					errors.push_back(prefix + godot::String("trou(s) invalide(s) (intersection, sommet hors contour ou géométrie dégénérée)."));
				}
			}
		}
		return errors;
	}

	godot::Ref<godot::ArrayMesh> VoxelShape::build_preview_mesh() const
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
				// Godot front faces use clockwise winding: reverse the fan triangle.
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
		mesh->surface_set_material(0, default_shape_material());
		return mesh;
	}

	godot::Vector3 VoxelShape::face_centroid(int index) const
	{
		const std::vector<Vector3> positions = polygon_positions(index);
		if (positions.empty())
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

	godot::Vector3 VoxelShape::face_normal(int index) const
	{
		const std::vector<Vector3> positions = polygon_positions(index);
		return polygon_normal(positions);
	}

	godot::String VoxelShape::push_pull_profile(const godot::PackedVector3Array &profile, const godot::Vector3 &normal, float depth, const godot::String &slot)
	{
		return push_pull_profile_with_holes(profile, godot::Array(), normal, depth, slot);
	}

	godot::String VoxelShape::push_pull_profile_with_holes(const godot::PackedVector3Array &profile, const godot::Array &holes, const godot::Vector3 &normal, float depth, const godot::String &slot)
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
		std::vector<std::vector<Vector3>> hole_points;
		if (holes.size() > 8)
		{
			return godot::String("Trop de trous (8 maximum).");
		}
		for (int64_t hi = 0; hi < holes.size(); ++hi)
		{
			std::vector<Vector3> hp;
			const godot::Variant hole_value = holes[hi];
			if (hole_value.get_type() == godot::Variant::PACKED_VECTOR3_ARRAY)
			{
				const godot::PackedVector3Array packed = hole_value;
				hp.reserve(static_cast<std::size_t>(packed.size()));
				for (int64_t k = 0; k < packed.size(); ++k)
				{
					hp.push_back(packed[k]);
				}
			}
			else if (hole_value.get_type() == godot::Variant::ARRAY)
			{
				const godot::Array arr = hole_value;
				hp.reserve(static_cast<std::size_t>(arr.size()));
				for (int64_t k = 0; k < arr.size(); ++k)
				{
					const godot::Variant entry = arr[k];
					if (entry.get_type() == godot::Variant::VECTOR3)
					{
						hp.push_back(Vector3(entry));
					}
					else if (entry.get_type() == godot::Variant::ARRAY)
					{
						const godot::Array coords = entry;
						if (coords.size() < 3)
						{
							return godot::String("Trou invalide.");
						}
						hp.push_back(Vector3(static_cast<float>(coords[0]), static_cast<float>(coords[1]), static_cast<float>(coords[2])));
					}
					else
					{
						return godot::String("Trou invalide.");
					}
				}
			}
			else
			{
				return godot::String("Trou invalide.");
			}
			if (hp.size() < 3 || hp.size() > 64)
			{
				return godot::String("Trou invalide (3 à 64 points attendus).");
			}
			for (const Vector3 &p : hp)
			{
				if (!std::isfinite(p.x) || !std::isfinite(p.y) || !std::isfinite(p.z))
				{
					return godot::String("Point de trou non fini.");
				}
				if (std::abs((p - origin).dot(unit_normal)) > 2.0e-3f)
				{
					return godot::String("Le trou doit être coplanaire au profil.");
				}
			}
			hole_points.push_back(std::move(hp));
		}
		if (!hole_points.empty() && !csg_face_with_holes_is_valid(points, hole_points, unit_normal))
		{
			return godot::String("Trou invalide (intersection, sommet hors contour ou géométrie dégénérée).");
		}
		std::string slot_name = std::string(slot.utf8().get_data());
		if (slot_name.empty())
		{
			if (array_contains(_slots, godot::String("top")))
			{
				slot_name = "top";
			}
			else if (!_slots.is_empty())
			{
				slot_name = std::string(godot::String(_slots[0]).utf8().get_data());
			}
			else
			{
				slot_name = "top";
			}
		}
		std::vector<CsgPolygon> cutter = csg_make_profile_prism(points, unit_normal, depth, slot_name);
		if (cutter.empty())
		{
			return godot::String("Profil invalide (polygone simple non dégénéré attendu).");
		}
		for (const std::vector<Vector3> &hp : hole_points)
		{
			const std::vector<CsgPolygon> hole_cutter = csg_make_profile_prism(hp, unit_normal, depth, slot_name);
			if (hole_cutter.empty())
			{
				return godot::String("Trou invalide.");
			}
			cutter = csg_subtract(cutter, hole_cutter);
			if (cutter.empty())
			{
				return godot::String("Trou invalide.");
			}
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
		_register_slots(result);
		_set_csg_polygons(result);
		emit_changed();
		return {};
	}

	godot::String VoxelShape::add_box(const godot::Vector3 &minimum, const godot::Vector3 &maximum)
	{
		if (maximum.x - minimum.x <= 1.0e-4f || maximum.y - minimum.y <= 1.0e-4f || maximum.z - minimum.z <= 1.0e-4f)
		{
			return godot::String("Boîte invalide : les bornes maximales doivent dépasser les bornes minimales.");
		}
		const std::vector<CsgPolygon> current = _csg_polygons();
		const std::vector<CsgPolygon> box = csg_make_box(minimum, maximum, "side", "top", "bottom");
		const std::vector<CsgPolygon> result = csg_union(current, box);
		_register_slots(result);
		_set_csg_polygons(result);
		emit_changed();
		return {};
	}

	godot::String VoxelShape::subtract_box(const godot::Vector3 &minimum, const godot::Vector3 &maximum)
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
		const std::vector<CsgPolygon> box = csg_make_box(minimum, maximum, "side", "top", "bottom");
		const std::vector<CsgPolygon> result = csg_subtract(current, box);
		if (result.empty())
		{
			return godot::String("La soustraction supprimerait toute la matière de la forme.");
		}
		_register_slots(result);
		_set_csg_polygons(result);
		emit_changed();
		return {};
	}

	bool VoxelShape::is_full_cube() const
	{
		return csg_is_full_unit_cube(_csg_polygons());
	}

	bool VoxelShape::point_inside(const godot::Vector3 &point) const
	{
		return csg_point_inside(_csg_polygons(), point);
	}

	godot::Array VoxelShape::get_shells() const
	{
		const CsgShapeAnalysis analysis = csg_analyze_shape(_csg_polygons());
		godot::Array shells;
		for (const CsgShell &shell : analysis.shells)
		{
			godot::Dictionary entry;
			entry["outer"] = shell.outer;
			entry["signed_volume"] = shell.signed_volume;
			entry["volume"] = std::abs(shell.signed_volume);
			entry["area"] = shell.area;
			entry["polygons"] = shell.polygon_count;
			shells.push_back(entry);
		}
		return shells;
	}

	godot::Dictionary VoxelShape::get_mesh_info() const
	{
		const std::vector<CsgPolygon> polygons = _csg_polygons();
		const CsgShapeAnalysis analysis = csg_analyze_shape(polygons);
		godot::Dictionary info;
		info["polygons"] = polygon_count();
		info["triangles"] = analysis.triangle_count;
		info["shells"] = static_cast<int>(analysis.shells.size());
		info["outer_shells"] = analysis.outer_shells;
		info["inner_shells"] = analysis.inner_shells;
		info["material_volume"] = analysis.material_volume;
		info["closed"] = analysis.closed;
		info["is_full_cube"] = csg_is_full_unit_cube(polygons);
		return info;
	}


	// ==================================================================
	// VoxelMaterial
	// ==================================================================

	void VoxelMaterial::_bind_methods()
	{
		godot::ClassDB::bind_method(godot::D_METHOD("set_material_id", "id"), &VoxelMaterial::set_material_id);
		godot::ClassDB::bind_method(godot::D_METHOD("get_material_id"), &VoxelMaterial::get_material_id);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::STRING, "material_id"), "set_material_id", "get_material_id");
		godot::ClassDB::bind_method(godot::D_METHOD("set_display_name", "name"), &VoxelMaterial::set_display_name);
		godot::ClassDB::bind_method(godot::D_METHOD("get_display_name"), &VoxelMaterial::get_display_name);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::STRING, "display_name"), "set_display_name", "get_display_name");
		godot::ClassDB::bind_method(godot::D_METHOD("set_atlas_texture", "texture"), &VoxelMaterial::set_atlas_texture);
		godot::ClassDB::bind_method(godot::D_METHOD("get_atlas_texture"), &VoxelMaterial::get_atlas_texture);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::OBJECT, "atlas_texture", godot::PROPERTY_HINT_RESOURCE_TYPE, "Texture2D"), "set_atlas_texture", "get_atlas_texture");
		godot::ClassDB::bind_method(godot::D_METHOD("set_atlas_columns", "columns"), &VoxelMaterial::set_atlas_columns);
		godot::ClassDB::bind_method(godot::D_METHOD("get_atlas_columns"), &VoxelMaterial::get_atlas_columns);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::INT, "atlas_columns"), "set_atlas_columns", "get_atlas_columns");
		godot::ClassDB::bind_method(godot::D_METHOD("set_atlas_rows", "rows"), &VoxelMaterial::set_atlas_rows);
		godot::ClassDB::bind_method(godot::D_METHOD("get_atlas_rows"), &VoxelMaterial::get_atlas_rows);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::INT, "atlas_rows"), "set_atlas_rows", "get_atlas_rows");
		godot::ClassDB::bind_method(godot::D_METHOD("set_tint", "tint"), &VoxelMaterial::set_tint);
		godot::ClassDB::bind_method(godot::D_METHOD("get_tint"), &VoxelMaterial::get_tint);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::COLOR, "tint"), "set_tint", "get_tint");
		godot::ClassDB::bind_method(godot::D_METHOD("set_roughness", "roughness"), &VoxelMaterial::set_roughness);
		godot::ClassDB::bind_method(godot::D_METHOD("get_roughness"), &VoxelMaterial::get_roughness);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::FLOAT, "roughness"), "set_roughness", "get_roughness");
		godot::ClassDB::bind_method(godot::D_METHOD("set_metallic", "metallic"), &VoxelMaterial::set_metallic);
		godot::ClassDB::bind_method(godot::D_METHOD("get_metallic"), &VoxelMaterial::get_metallic);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::FLOAT, "metallic"), "set_metallic", "get_metallic");
		godot::ClassDB::bind_method(godot::D_METHOD("set_alpha_mode", "mode"), &VoxelMaterial::set_alpha_mode);
		godot::ClassDB::bind_method(godot::D_METHOD("get_alpha_mode"), &VoxelMaterial::get_alpha_mode);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::STRING, "alpha_mode"), "set_alpha_mode", "get_alpha_mode");
		godot::ClassDB::bind_method(godot::D_METHOD("set_cull_mode", "mode"), &VoxelMaterial::set_cull_mode);
		godot::ClassDB::bind_method(godot::D_METHOD("get_cull_mode"), &VoxelMaterial::get_cull_mode);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::STRING, "cull_mode"), "set_cull_mode", "get_cull_mode");
		godot::ClassDB::bind_method(godot::D_METHOD("set_emission_color", "color"), &VoxelMaterial::set_emission_color);
		godot::ClassDB::bind_method(godot::D_METHOD("get_emission_color"), &VoxelMaterial::get_emission_color);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::COLOR, "emission_color"), "set_emission_color", "get_emission_color");
		godot::ClassDB::bind_method(godot::D_METHOD("set_emission_energy", "energy"), &VoxelMaterial::set_emission_energy);
		godot::ClassDB::bind_method(godot::D_METHOD("get_emission_energy"), &VoxelMaterial::get_emission_energy);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::FLOAT, "emission_energy"), "set_emission_energy", "get_emission_energy");
		godot::ClassDB::bind_method(godot::D_METHOD("render_group_key"), &VoxelMaterial::render_group_key);
	}

	void VoxelMaterial::set_material_id(const godot::String &id) { _material_id = id; emit_changed(); }
	godot::String VoxelMaterial::get_material_id() const { return _material_id; }
	void VoxelMaterial::set_display_name(const godot::String &name) { _display_name = name; emit_changed(); }
	godot::String VoxelMaterial::get_display_name() const { return _display_name; }
	void VoxelMaterial::set_atlas_texture(const godot::Ref<godot::Texture2D> &texture) { _atlas_texture = texture; emit_changed(); }
	godot::Ref<godot::Texture2D> VoxelMaterial::get_atlas_texture() const { return _atlas_texture; }
	void VoxelMaterial::set_atlas_columns(int columns) { _atlas_columns = std::max(1, columns); emit_changed(); }
	int VoxelMaterial::get_atlas_columns() const { return _atlas_columns; }
	void VoxelMaterial::set_atlas_rows(int rows) { _atlas_rows = std::max(1, rows); emit_changed(); }
	int VoxelMaterial::get_atlas_rows() const { return _atlas_rows; }
	void VoxelMaterial::set_tint(const godot::Color &tint) { _tint = tint; emit_changed(); }
	godot::Color VoxelMaterial::get_tint() const { return _tint; }
	void VoxelMaterial::set_roughness(float roughness) { _roughness = std::clamp(roughness, 0.0f, 1.0f); emit_changed(); }
	float VoxelMaterial::get_roughness() const { return _roughness; }
	void VoxelMaterial::set_metallic(float metallic) { _metallic = std::clamp(metallic, 0.0f, 1.0f); emit_changed(); }
	float VoxelMaterial::get_metallic() const { return _metallic; }
	void VoxelMaterial::set_alpha_mode(const godot::String &mode) { _alpha_mode = mode; emit_changed(); }
	godot::String VoxelMaterial::get_alpha_mode() const { return _alpha_mode; }
	void VoxelMaterial::set_cull_mode(const godot::String &mode) { _cull_mode = mode; emit_changed(); }
	godot::String VoxelMaterial::get_cull_mode() const { return _cull_mode; }
	void VoxelMaterial::set_emission_color(const godot::Color &color) { _emission_color = color; emit_changed(); }
	godot::Color VoxelMaterial::get_emission_color() const { return _emission_color; }
	void VoxelMaterial::set_emission_energy(float energy) { _emission_energy = std::max(0.0f, energy); emit_changed(); }
	float VoxelMaterial::get_emission_energy() const { return _emission_energy; }

	int VoxelMaterial::get_alpha_mode_value() const noexcept
	{
		if (_alpha_mode == "alpha_scissor")
		{
			return 1;
		}
		if (_alpha_mode == "alpha_blend")
		{
			return 2;
		}
		return 0;
	}

	bool VoxelMaterial::is_alpha_blend() const noexcept
	{
		return _alpha_mode == "alpha_blend";
	}

	godot::String VoxelMaterial::render_group_key() const
	{
		const int64_t texture_id = _atlas_texture.is_valid() ? static_cast<int64_t>(_atlas_texture->get_instance_id()) : 0;
		godot::String key;
		key += "tex=" + godot::String::num_int64(texture_id);
		key += "|grid=" + godot::String::num_int64(_atlas_columns) + "x" + godot::String::num_int64(_atlas_rows);
		key += "|tint=" + godot::String::num(_tint.r, 5) + "," + godot::String::num(_tint.g, 5) + "," + godot::String::num(_tint.b, 5) + "," + godot::String::num(_tint.a, 5);
		key += "|rough=" + godot::String::num(_roughness, 5);
		key += "|metal=" + godot::String::num(_metallic, 5);
		key += "|alpha=" + _alpha_mode;
		key += "|cull=" + _cull_mode;
		key += "|em=" + godot::String::num(_emission_color.r, 5) + "," + godot::String::num(_emission_color.g, 5) + "," + godot::String::num(_emission_color.b, 5) + "/" + godot::String::num(_emission_energy, 5);
		return key;
	}

	// ==================================================================
	// VoxelDefinition
	// ==================================================================

	void VoxelDefinition::_bind_methods()
	{
		godot::ClassDB::bind_method(godot::D_METHOD("set_registry_id", "id"), &VoxelDefinition::set_registry_id);
		godot::ClassDB::bind_method(godot::D_METHOD("get_registry_id"), &VoxelDefinition::get_registry_id);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::INT, "registry_id"), "set_registry_id", "get_registry_id");
		godot::ClassDB::bind_method(godot::D_METHOD("set_display_name", "name"), &VoxelDefinition::set_display_name);
		godot::ClassDB::bind_method(godot::D_METHOD("get_display_name"), &VoxelDefinition::get_display_name);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::STRING, "display_name"), "set_display_name", "get_display_name");
		godot::ClassDB::bind_method(godot::D_METHOD("set_render_shape", "shape"), &VoxelDefinition::set_render_shape);
		godot::ClassDB::bind_method(godot::D_METHOD("get_render_shape"), &VoxelDefinition::get_render_shape);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::OBJECT, "render_shape", godot::PROPERTY_HINT_RESOURCE_TYPE, "VoxelShape"), "set_render_shape", "get_render_shape");
		godot::ClassDB::bind_method(godot::D_METHOD("set_collision_shape", "shape"), &VoxelDefinition::set_collision_shape);
		godot::ClassDB::bind_method(godot::D_METHOD("get_collision_shape"), &VoxelDefinition::get_collision_shape);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::OBJECT, "collision_shape", godot::PROPERTY_HINT_RESOURCE_TYPE, "VoxelCollisionShape"), "set_collision_shape", "get_collision_shape");
		godot::ClassDB::bind_method(godot::D_METHOD("set_material_id", "material_id"), &VoxelDefinition::set_material_id);
		godot::ClassDB::bind_method(godot::D_METHOD("get_material_id"), &VoxelDefinition::get_material_id);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::STRING, "material_id"), "set_material_id", "get_material_id");
		godot::ClassDB::bind_method(godot::D_METHOD("set_slots", "slots"), &VoxelDefinition::set_slots);
		godot::ClassDB::bind_method(godot::D_METHOD("get_slots"), &VoxelDefinition::get_slots);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::DICTIONARY, "slots"), "set_slots", "get_slots");
		godot::ClassDB::bind_method(godot::D_METHOD("set_tags", "tags"), &VoxelDefinition::set_tags);
		godot::ClassDB::bind_method(godot::D_METHOD("get_tags"), &VoxelDefinition::get_tags);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::PACKED_STRING_ARRAY, "tags"), "set_tags", "get_tags");
		godot::ClassDB::bind_method(godot::D_METHOD("set_light", "light"), &VoxelDefinition::set_light);
		godot::ClassDB::bind_method(godot::D_METHOD("get_light"), &VoxelDefinition::get_light);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::DICTIONARY, "light"), "set_light", "get_light");
	}

	void VoxelDefinition::set_registry_id(int id) { _registry_id = id; emit_changed(); }
	int VoxelDefinition::get_registry_id() const { return _registry_id; }
	void VoxelDefinition::set_display_name(const godot::String &name) { _display_name = name; emit_changed(); }
	godot::String VoxelDefinition::get_display_name() const { return _display_name; }
	void VoxelDefinition::set_render_shape(const godot::Ref<VoxelShape> &shape) { _render_shape = shape; emit_changed(); }
	godot::Ref<VoxelShape> VoxelDefinition::get_render_shape() const { return _render_shape; }
	void VoxelDefinition::set_collision_shape(const godot::Ref<VoxelCollisionShape> &shape) { _collision_shape = shape; emit_changed(); }
	godot::Ref<VoxelCollisionShape> VoxelDefinition::get_collision_shape() const { return _collision_shape; }
	void VoxelDefinition::set_material_id(const godot::String &material_id) { _material_id = material_id; emit_changed(); }
	godot::String VoxelDefinition::get_material_id() const { return _material_id; }
	void VoxelDefinition::set_slots(const godot::Dictionary &slots) { _slots = slots; emit_changed(); }
	godot::Dictionary VoxelDefinition::get_slots() const { return _slots; }
	void VoxelDefinition::set_tags(const godot::PackedStringArray &tags) { _tags = tags; emit_changed(); }
	godot::PackedStringArray VoxelDefinition::get_tags() const { return _tags; }
	void VoxelDefinition::set_light(const godot::Dictionary &light) { _light = light; emit_changed(); }
	godot::Dictionary VoxelDefinition::get_light() const { return _light; }

	// ==================================================================
	// VoxelRegistry
	// ==================================================================

	void VoxelRegistry::_bind_methods()
	{
		godot::ClassDB::bind_method(godot::D_METHOD("set_definitions", "definitions"), &VoxelRegistry::set_definitions);
		godot::ClassDB::bind_method(godot::D_METHOD("get_definitions"), &VoxelRegistry::get_definitions);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::ARRAY, "definitions", godot::PROPERTY_HINT_ARRAY_TYPE, "VoxelDefinition"), "set_definitions", "get_definitions");
		godot::ClassDB::bind_method(godot::D_METHOD("set_materials", "materials"), &VoxelRegistry::set_materials);
		godot::ClassDB::bind_method(godot::D_METHOD("get_materials"), &VoxelRegistry::get_materials);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::ARRAY, "materials", godot::PROPERTY_HINT_ARRAY_TYPE, "VoxelMaterial"), "set_materials", "get_materials");
		godot::ClassDB::bind_method(godot::D_METHOD("add_material", "material"), &VoxelRegistry::add_material);
		godot::ClassDB::bind_method(godot::D_METHOD("get_material", "material_id"), &VoxelRegistry::get_material);
		godot::ClassDB::bind_method(godot::D_METHOD("add_definition", "definition"), &VoxelRegistry::add_definition);
		godot::ClassDB::bind_method(godot::D_METHOD("get_definition", "registry_id"), &VoxelRegistry::get_definition);
		godot::ClassDB::bind_method(godot::D_METHOD("get_definition_ids"), &VoxelRegistry::get_definition_ids);
		godot::ClassDB::bind_method(godot::D_METHOD("validate"), &VoxelRegistry::validate);
		godot::ClassDB::bind_method(godot::D_METHOD("make_material_for_group", "group"), &VoxelRegistry::make_material_for_group);
		godot::ClassDB::bind_method(godot::D_METHOD("make_fallback_material"), &VoxelRegistry::make_fallback_material);
		godot::ClassDB::bind_method(godot::D_METHOD("build_definition_mesh", "definition", "orientation"), &VoxelRegistry::build_definition_mesh, DEFVAL(0));
		godot::ClassDB::bind_method(godot::D_METHOD("debug_mesh_volume", "volume_data", "neighbour_volumes"), &VoxelRegistry::debug_mesh_volume, DEFVAL(godot::Dictionary()));
	}

	void VoxelRegistry::set_definitions(const godot::Array &definitions)
	{
		_definitions = definitions;
		emit_changed();
	}

	godot::Array VoxelRegistry::get_definitions() const
	{
		return _definitions;
	}

	void VoxelRegistry::set_materials(const godot::Array &materials)
	{
		_materials = materials;
		_render_groups_dirty = true;
		emit_changed();
	}

	godot::Array VoxelRegistry::get_materials() const
	{
		return _materials;
	}

	void VoxelRegistry::add_material(const godot::Ref<VoxelMaterial> &material)
	{
		if (material.is_valid())
		{
			_materials.push_back(material);
			_render_groups_dirty = true;
			emit_changed();
		}
	}

	godot::Ref<VoxelMaterial> VoxelRegistry::get_material(const godot::String &material_id) const
	{
		for (int64_t i = 0; i < _materials.size(); ++i)
		{
			const godot::Ref<VoxelMaterial> material = _materials[i];
			if (material.is_valid() && material->get_material_id() == material_id)
			{
				return material;
			}
		}
		return {};
	}

	void VoxelRegistry::add_definition(const godot::Ref<VoxelDefinition> &definition)
	{
		if (definition.is_valid())
		{
			_definitions.push_back(definition);
			emit_changed();
		}
	}

	godot::Ref<VoxelDefinition> VoxelRegistry::get_definition(int registry_id) const
	{
		for (int64_t i = 0; i < _definitions.size(); ++i)
		{
			const godot::Ref<VoxelDefinition> definition = _definitions[i];
			if (definition.is_valid() && definition->get_registry_id() == registry_id)
			{
				return definition;
			}
		}
		return {};
	}

	godot::PackedInt32Array VoxelRegistry::get_definition_ids() const
	{
		godot::PackedInt32Array ids;
		for (int64_t i = 0; i < _definitions.size(); ++i)
		{
			const godot::Ref<VoxelDefinition> definition = _definitions[i];
			if (definition.is_valid())
			{
				ids.push_back(definition->get_registry_id());
			}
		}
		return ids;
	}

	godot::Array VoxelRegistry::validate() const
	{
		godot::Array errors;
		std::vector<int> seen;
		for (int64_t i = 0; i < _definitions.size(); ++i)
		{
			const godot::Ref<VoxelDefinition> definition = _definitions[i];
			if (definition.is_null())
			{
				errors.push_back("Définition vide dans le registre.");
				continue;
			}
			const int id = definition->get_registry_id();
			if (id <= 0)
			{
				errors.push_back("Un voxel doit avoir un registry_id strictement positif.");
			}
			if (std::find(seen.begin(), seen.end(), id) != seen.end())
			{
				errors.push_back("registry_id dupliqué : " + godot::String::num_int64(id) + ".");
			}
			seen.push_back(id);
			const godot::Ref<VoxelShape> shape = definition->get_render_shape();
			if (shape.is_null())
			{
				errors.push_back("Le voxel " + godot::String::num_int64(id) + " n'a pas de forme de rendu.");
				continue;
			}
			const godot::Array shape_errors = shape->validate();
			for (int64_t k = 0; k < shape_errors.size(); ++k)
			{
				errors.push_back("Voxel " + godot::String::num_int64(id) + " : " + godot::String(shape_errors[k]));
			}
			const godot::String material_id = definition->get_material_id();
			if (material_id.is_empty() || get_material(material_id).is_null())
			{
				errors.push_back("Le voxel " + godot::String::num_int64(id) + " référence un matériau introuvable.");
			}
			const godot::Ref<VoxelCollisionShape> collision = definition->get_collision_shape();
			if (collision.is_valid())
			{
				const godot::Array collision_errors = collision->validate();
				for (int64_t k = 0; k < collision_errors.size(); ++k)
				{
					errors.push_back("Voxel " + godot::String::num_int64(id) + " collision : " + godot::String(collision_errors[k]));
				}
			}
		}
		for (int64_t i = 0; i < _materials.size(); ++i)
		{
			const godot::Ref<VoxelMaterial> material = _materials[i];
			if (material.is_null() || material->get_material_id().is_empty())
			{
				errors.push_back("Matériau invalide dans le registre.");
			}
		}
		return errors;
	}

	const VoxelRegistry::RenderGroups &VoxelRegistry::_build_render_groups() const
	{
		if (!_render_groups_dirty)
		{
			return _render_groups_cache;
		}
		_render_groups_cache = RenderGroups{};
		for (int64_t i = 0; i < _materials.size(); ++i)
		{
			const godot::Ref<VoxelMaterial> material = _materials[i];
			if (material.is_null())
			{
				continue;
			}
			const godot::String key = material->render_group_key();
			bool found = false;
			for (const godot::String &existing : _render_groups_cache.keys)
			{
				if (existing == key)
				{
					found = true;
					break;
				}
			}
			if (!found)
			{
				_render_groups_cache.keys.push_back(key);
				_render_groups_cache.representatives.push_back(material);
			}
		}
		_render_groups_dirty = false;
		return _render_groups_cache;
	}

	godot::Ref<godot::Shader> VoxelRegistry::_get_base_shader(bool alpha_blend) const
	{
		godot::Ref<godot::Shader> &slot = alpha_blend ? _shader_blend : _shader_opaque;
		if (slot.is_valid())
		{
			return slot;
		}
		godot::Ref<godot::Shader> base = godot::ResourceLoader::get_singleton()->load("res://addons/voxel_framework/shaders/voxel_base.gdshader");
		if (base.is_valid() && alpha_blend)
		{
			godot::Ref<godot::Shader> blend;
			blend.instantiate();
			godot::String code = base->get_code();
			const godot::String marker = "shader_type spatial;";
			const int marker_index = code.find(marker);
			if (marker_index >= 0)
			{
				code = code.substr(0, marker_index + marker.length()) + "\n#define VOXEL_ALPHA_BLEND" + code.substr(marker_index + marker.length());
			}
			else
			{
				code = "#define VOXEL_ALPHA_BLEND\n" + code;
			}
			blend->set_code(code);
			slot = blend;
		}
		else
		{
			slot = base;
		}
		return slot;
	}

	godot::Ref<godot::ShaderMaterial> VoxelRegistry::make_fallback_material() const
	{
		godot::Ref<godot::ShaderMaterial> material;
		material.instantiate();
		material->set_shader(_get_base_shader(false));
		material->set_shader_parameter("albedo_texture", godot::Variant());
		material->set_shader_parameter("atlas_columns", 1);
		material->set_shader_parameter("atlas_rows", 1);
		material->set_shader_parameter("tint", godot::Color(0.78f, 0.82f, 0.9f, 1.0f));
		material->set_shader_parameter("roughness", 0.9f);
		material->set_shader_parameter("metallic", 0.0f);
		material->set_shader_parameter("alpha_mode", 0);
		material->set_shader_parameter("cull_back", true);
		material->set_shader_parameter("emission_color", godot::Color(0, 0, 0, 1));
		material->set_shader_parameter("emission_energy", 0.0f);
		return material;
	}

	godot::Ref<godot::ShaderMaterial> VoxelRegistry::make_material_for_group(int group) const
	{
		const RenderGroups &groups = _build_render_groups();
		if (group < 0 || static_cast<std::size_t>(group) >= groups.representatives.size())
		{
			return make_fallback_material();
		}
		const godot::Ref<VoxelMaterial> source = groups.representatives[static_cast<std::size_t>(group)];
		godot::Ref<godot::ShaderMaterial> material;
		material.instantiate();
		material->set_shader(_get_base_shader(source->is_alpha_blend()));
		material->set_shader_parameter("albedo_texture", source->get_atlas_texture());
		material->set_shader_parameter("atlas_columns", source->get_atlas_columns());
		material->set_shader_parameter("atlas_rows", source->get_atlas_rows());
		material->set_shader_parameter("tint", source->get_tint());
		material->set_shader_parameter("roughness", source->get_roughness());
		material->set_shader_parameter("metallic", source->get_metallic());
		material->set_shader_parameter("alpha_mode", source->get_alpha_mode_value());
		material->set_shader_parameter("cull_back", source->get_cull_mode() == "back");
		material->set_shader_parameter("emission_color", source->get_emission_color());
		material->set_shader_parameter("emission_energy", source->get_emission_energy());
		return material;
	}

	MeshSpec VoxelRegistry::make_mesh_spec() const
	{
		MeshSpec spec;
		const RenderGroups &groups = _build_render_groups();
		spec.render_group_count = static_cast<std::int32_t>(groups.representatives.size());
		for (int64_t i = 0; i < _definitions.size(); ++i)
		{
			const godot::Ref<VoxelDefinition> definition = _definitions[i];
			if (definition.is_null())
			{
				continue;
			}
			const godot::Ref<VoxelShape> shape = definition->get_render_shape();
			if (shape.is_null())
			{
				continue;
			}
			const godot::Ref<VoxelMaterial> material = get_material(definition->get_material_id());
			std::int32_t group = spec.render_group_count;
			int cols = 1;
			int rows = 1;
			bool alpha_blend = false;
			if (material.is_valid())
			{
				const godot::String key = material->render_group_key();
				for (std::size_t g = 0; g < groups.keys.size(); ++g)
				{
					if (groups.keys[g] == key)
					{
						group = static_cast<std::int32_t>(g);
						break;
					}
				}
				cols = std::max(1, material->get_atlas_columns());
				rows = std::max(1, material->get_atlas_rows());
				alpha_blend = material->is_alpha_blend();
			}
			const godot::Dictionary slots = definition->get_slots();
			const std::vector<CsgPolygon> base = shape->csg_polygons();
			const bool full_cube = shape->is_full_cube();
			ShapeDefinition definition_spec;
			definition_spec.id = definition->get_registry_id();
			definition_spec.render_group = group;
			definition_spec.alpha_blend = alpha_blend;
			for (int orientation = 0; orientation < 8; ++orientation)
			{
				const std::vector<CsgPolygon> oriented = orient_shape_polygons(base, orientation & 3, (orientation & 4) != 0);
				OrientedShape oriented_shape;
				for (const CsgPolygon &polygon : oriented)
				{
					if (polygon.vertices.size() < 3)
					{
						continue;
					}
					ShapePolygon baked_polygon;
					baked_polygon.normal = polygon.plane.normal;
					baked_polygon.boundary = boundary_direction_of(polygon.vertices);
					const godot::String slot_name(polygon.slot.c_str());
					const BakedSlot slot = make_baked_slot(slots, slot_name, cols, rows);
					baked_polygon.vertices.reserve(polygon.vertices.size());
					for (const CsgVertex &vertex : polygon.vertices)
					{
						MeshVertex baked_vertex;
						baked_vertex.position = vertex.position;
						baked_vertex.normal = polygon.plane.normal;
						baked_vertex.uv = {
							(static_cast<float>(slot.start_col) + vertex.uv.x * slot.span_w) / static_cast<float>(cols),
							(static_cast<float>(slot.start_row) + vertex.uv.y * slot.span_h) / static_cast<float>(rows)};
						baked_vertex.flipbook = slot.flipbook;
						baked_polygon.vertices.push_back(baked_vertex);
					}
					if (baked_polygon.boundary >= 0)
					{
						oriented_shape.has_outer[static_cast<std::size_t>(baked_polygon.boundary)] = true;
						oriented_shape.outer[static_cast<std::size_t>(baked_polygon.boundary)].push_back(std::move(baked_polygon));
					}
					else
					{
						oriented_shape.inner.push_back(std::move(baked_polygon));
					}
				}
				oriented_shape.has_inner = !oriented_shape.inner.empty();
				oriented_shape.is_full_cube = full_cube;
				definition_spec.orientations[static_cast<std::size_t>(orientation)] = std::move(oriented_shape);
			}
			spec.shapes.push_back(std::move(definition_spec));
		}
		spec.finalize(make_fallback_cube_shape(), spec.render_group_count);
		return spec;
	}

	CollisionSpec VoxelRegistry::make_collision_spec() const
	{
		CollisionSpec spec;
		std::unordered_map<std::uint64_t, int32_t> by_hash;
		for (int64_t i = 0; i < _definitions.size(); ++i)
		{
			const godot::Ref<VoxelDefinition> definition = _definitions[i];
			if (definition.is_null())
			{
				continue;
			}
			const godot::Ref<VoxelCollisionShape> collision = definition->get_collision_shape();
			if (collision.is_null())
			{
				continue;
			}
			const std::vector<CsgPolygon> polygons = collision->csg_polygons();
			if (polygons.empty())
			{
				continue;
			}
			const std::uint64_t hash = collision_geometry_hash(polygons);
			int32_t shape_index = -1;
			const auto found = by_hash.find(hash);
			if (found != by_hash.end())
			{
				shape_index = found->second;
			}
			else
			{
				CollisionShapeSpec shape;
				shape.key_hash = hash;
				shape.full_cube = csg_is_full_unit_cube(polygons);
				for (int orientation = 0; orientation < 8; ++orientation)
				{
					const std::vector<CsgPolygon> oriented = orient_collision_polygons(polygons, orientation & 3, (orientation & 4) != 0);
					for (const CsgPolygon &polygon : oriented)
					{
						std::vector<Vector3> positions;
						positions.reserve(polygon.vertices.size());
						for (const CsgVertex &vertex : polygon.vertices)
						{
							positions.push_back(vertex.position);
						}
						if (positions.size() >= 3)
						{
							shape.faces[static_cast<std::size_t>(orientation)].push_back(std::move(positions));
						}
					}
				}
				shape_index = static_cast<int32_t>(spec.shapes.size());
				spec.shapes.push_back(std::move(shape));
				by_hash.emplace(hash, shape_index);
			}
			spec.voxel_shape[definition->get_registry_id()] = shape_index;
		}
		std::uint64_t version = 1469598103934665603ull;
		for (const CollisionShapeSpec &shape : spec.shapes)
		{
			version ^= shape.key_hash;
			version *= 1099511628211ull;
		}
		for (const auto &[voxel_id, shape_index] : spec.voxel_shape)
		{
			version ^= static_cast<std::uint64_t>(static_cast<std::uint32_t>(voxel_id)) << 32 | static_cast<std::uint32_t>(shape_index);
			version *= 1099511628211ull;
		}
		spec.version_hash = version == 0 ? 1u : version;
		int32_t max_voxel_id = -1;
		for (const auto &[voxel_id, shape_index] : spec.voxel_shape)
		{
			max_voxel_id = std::max(max_voxel_id, voxel_id);
		}
		if (max_voxel_id >= 0)
		{
			const std::size_t lookup_size = static_cast<std::size_t>(max_voxel_id) + 1;
			spec.voxel_shape_fast.assign(std::min<std::size_t>(lookup_size, 4096), -1);
			for (const auto &[voxel_id, shape_index] : spec.voxel_shape)
			{
				if (voxel_id > 0 && static_cast<std::size_t>(voxel_id) < spec.voxel_shape_fast.size())
				{
					spec.voxel_shape_fast[static_cast<std::size_t>(voxel_id)] = shape_index;
				}
			}
		}
		return spec;
	}

	godot::Dictionary VoxelRegistry::debug_mesh_volume(const godot::Dictionary &volume_data, const godot::Dictionary &neighbour_volumes) const
	{
		godot::Dictionary result;
		Volume volume;
		if (!parse_volume_dict(volume_data, volume))
		{
			return result;
		}
		auto spec = std::make_shared<MeshSpec>(make_mesh_spec());
		Mesher mesher(spec);
		NeighbourVolumes neighbours;
		std::array<std::shared_ptr<Volume>, kDirectionCount> storage;
		static constexpr const char *keys[kDirectionCount] = {"px", "nx", "py", "ny", "pz", "nz"};
		for (int direction = 0; direction < kDirectionCount; ++direction)
		{
			if (!neighbour_volumes.has(keys[direction]))
			{
				continue;
			}
			const godot::Variant value = neighbour_volumes[keys[direction]];
			if (value.get_type() != godot::Variant::DICTIONARY)
			{
				continue;
			}
			auto neighbour = std::make_shared<Volume>();
			if (parse_volume_dict(godot::Dictionary(value), *neighbour))
			{
				storage[static_cast<std::size_t>(direction)] = neighbour;
				neighbours.volumes[static_cast<std::size_t>(direction)] = std::move(neighbour);
			}
		}
		MeshStats stats;
		const MeshArrays arrays = mesher.build(volume, neighbours, false, &stats);
		godot::Array surfaces;
		for (const SurfaceArrays &surface_source : arrays.surfaces)
		{
			const int64_t count = static_cast<int64_t>(surface_source.vertices.size());
			godot::PackedVector3Array vertices;
			godot::PackedVector3Array normals;
			godot::PackedVector2Array uvs;
			godot::PackedFloat32Array flipbook;
			vertices.resize(count);
			normals.resize(count);
			uvs.resize(count);
			flipbook.resize(count * 4);
			godot::Vector3 *vertex_ptr = vertices.ptrw();
			godot::Vector3 *normal_ptr = normals.ptrw();
			godot::Vector2 *uv_ptr = uvs.ptrw();
			float *flipbook_ptr = flipbook.ptrw();
			for (int64_t i = 0; i < count; ++i)
			{
				const MeshVertex &vertex = surface_source.vertices[static_cast<std::size_t>(i)];
				vertex_ptr[i] = vertex.position;
				normal_ptr[i] = vertex.normal;
				uv_ptr[i] = vertex.uv;
				flipbook_ptr[i * 4 + 0] = vertex.flipbook.start_tile;
				flipbook_ptr[i * 4 + 1] = vertex.flipbook.frame_count;
				flipbook_ptr[i * 4 + 2] = vertex.flipbook.frame_stride;
				flipbook_ptr[i * 4 + 3] = vertex.flipbook.duration;
			}
			godot::Dictionary surface_dict;
			surface_dict["group"] = surface_source.group;
			surface_dict["alpha_blend"] = surface_source.alpha_blend;
			surface_dict["triangles"] = surface_source.triangle_count();
			surface_dict["vertices"] = vertices;
			surface_dict["normals"] = normals;
			surface_dict["uvs"] = uvs;
			surface_dict["flipbook"] = flipbook;
			surfaces.push_back(surface_dict);
		}
		result["surfaces"] = surfaces;
		result["triangles"] = arrays.total_triangle_count();
		result["stats"] = mesh_stats_to_dict(stats);
		return result;
	}

	godot::Ref<godot::ArrayMesh> VoxelRegistry::build_definition_mesh(const godot::Ref<VoxelDefinition> &definition, int orientation) const
	{
		godot::Ref<godot::ArrayMesh> empty;
		empty.instantiate();
		if (definition.is_null())
		{
			return empty;
		}
		godot::Ref<VoxelRegistry> single;
		single.instantiate();
		godot::Array defs;
		defs.push_back(definition);
		single->set_definitions(defs);
		single->set_materials(_materials.duplicate());
		auto spec = std::make_shared<MeshSpec>(single->make_mesh_spec());
		Volume volume;
		volume.allocate(Vector3i(1, 1, 1));
		volume.set_oriented(0, 0, 0, definition->get_registry_id(), static_cast<std::uint8_t>(orientation & 7));
		Mesher mesher(spec);
		const MeshArrays arrays = mesher.build(volume, {}, false);
		if (arrays.empty())
		{
			return empty;
		}
		std::vector<godot::Ref<godot::Material>> group_materials;
		group_materials.reserve(static_cast<std::size_t>(spec->render_group_count));
		for (std::int32_t g = 0; g < spec->render_group_count; ++g)
		{
			group_materials.push_back(single->make_material_for_group(g));
		}
		return mesh_from_arrays(arrays, group_materials, single->make_fallback_material());
	}

	godot::Ref<godot::ArrayMesh> mesh_from_arrays(const MeshArrays &arrays, const std::vector<godot::Ref<godot::Material>> &group_materials, const godot::Ref<godot::Material> &fallback_material)
	{
		godot::Ref<godot::ArrayMesh> mesh;
		mesh.instantiate();
		const godot::Mesh::ArrayFormat flags = static_cast<godot::Mesh::ArrayFormat>(godot::Mesh::ARRAY_CUSTOM_RGBA_FLOAT << godot::Mesh::ARRAY_FORMAT_CUSTOM0_SHIFT);
		for (const SurfaceArrays &surface_source : arrays.surfaces)
		{
			const int64_t count = static_cast<int64_t>(surface_source.vertices.size());
			if (count == 0)
			{
				continue;
			}
			godot::PackedVector3Array vertices;
			godot::PackedVector3Array normals;
			godot::PackedVector2Array uvs;
			godot::PackedFloat32Array flipbook;
			vertices.resize(count);
			normals.resize(count);
			uvs.resize(count);
			flipbook.resize(count * 4);
			for (int64_t i = 0; i < count; ++i)
			{
				const MeshVertex &vertex = surface_source.vertices[static_cast<std::size_t>(i)];
				vertices[i] = vertex.position;
				normals[i] = vertex.normal;
				uvs[i] = vertex.uv;
				flipbook[i * 4 + 0] = vertex.flipbook.start_tile;
				flipbook[i * 4 + 1] = vertex.flipbook.frame_count;
				flipbook[i * 4 + 2] = vertex.flipbook.frame_stride;
				flipbook[i * 4 + 3] = vertex.flipbook.duration;
			}
			godot::Array surface;
			surface.resize(godot::Mesh::ARRAY_MAX);
			surface[godot::Mesh::ARRAY_VERTEX] = vertices;
			surface[godot::Mesh::ARRAY_NORMAL] = normals;
			surface[godot::Mesh::ARRAY_TEX_UV] = uvs;
			surface[godot::Mesh::ARRAY_CUSTOM0] = flipbook;
			const int32_t surface_index = mesh->get_surface_count();
			mesh->add_surface_from_arrays(godot::Mesh::PRIMITIVE_TRIANGLES, surface, godot::TypedArray<godot::Array>(), godot::Dictionary(), flags);
			const godot::Ref<godot::Material> material = (surface_source.group >= 0 && static_cast<std::size_t>(surface_source.group) < group_materials.size() && group_materials[static_cast<std::size_t>(surface_source.group)].is_valid())
															 ? group_materials[static_cast<std::size_t>(surface_source.group)]
															 : fallback_material;
			if (material.is_valid() && surface_index >= 0)
			{
				mesh->surface_set_material(surface_index, material);
			}
		}
		return mesh;
	}

	godot::Ref<godot::StandardMaterial3D> default_shape_material()
	{
		godot::Ref<godot::StandardMaterial3D> material;
		material.instantiate();
		material->set_albedo(godot::Color(0.57f, 0.64f, 0.77f, 1.0f));
		material->set_roughness(0.88f);
		material->set_metallic(0.0f);
		material->set_cull_mode(godot::BaseMaterial3D::CULL_BACK);
		return material;
	}

	MeshSpec make_default_mesh_spec()
	{
		MeshSpec spec;
		spec.finalize(make_fallback_cube_shape(), 0);
		return spec;
	}
}
