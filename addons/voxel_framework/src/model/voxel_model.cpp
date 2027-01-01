#include "voxel_model.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <limits>
#include <map>
#include <set>
#include <string>
#include <vector>

#include <godot_cpp/classes/mesh.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/variant/basis.hpp>
#include <godot_cpp/variant/packed_color_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/packed_vector3_array.hpp>
#include <godot_cpp/variant/rect2i.hpp>

namespace vx
{
	namespace
	{
		constexpr float kPi = 3.14159265358979323846f;

		bool finite_vec(const Vector3 &v)
		{
			return std::isfinite(v.x) && std::isfinite(v.y) && std::isfinite(v.z);
		}

		Vector3 read_vec(const godot::Dictionary &dict, const char *key, const Vector3 &fallback = Vector3(0, 0, 0))
		{
			if (dict.has(key))
			{
				const godot::Variant value = dict[key];
				if (value.get_type() == godot::Variant::VECTOR3)
				{
					return value;
				}
			}
			return fallback;
		}

		std::string read_string(const godot::Dictionary &dict, const char *key, const char *fallback = "")
		{
			if (dict.has(key))
			{
				return std::string(godot::String(dict[key]).utf8().get_data());
			}
			return fallback;
		}

		float read_float(const godot::Dictionary &dict, const char *key, float fallback)
		{
			if (dict.has(key))
			{
				const godot::Variant value = dict[key];
				if (value.get_type() == godot::Variant::FLOAT || value.get_type() == godot::Variant::INT)
				{
					return static_cast<float>(value);
				}
			}
			return fallback;
		}

		void transform_polygons(std::vector<CsgPolygon> &polygons, const Vector3 &position, const Vector3 &rotation_degrees)
		{
			const godot::Basis basis = godot::Basis::from_euler(rotation_degrees * (kPi / 180.0f));
			for (CsgPolygon &polygon : polygons)
			{
				for (CsgVertex &vertex : polygon.vertices)
				{
					vertex.position = basis.xform(vertex.position) + position;
				}
				polygon.plane.normal = csg_polygon_normal(polygon.vertices);
				polygon.plane.w = polygon.vertices.empty() ? 0.0f : polygon.plane.normal.dot(polygon.vertices[0].position);
			}
		}

		bool read_profile_points(const godot::Dictionary &form, std::vector<Vector3> &out)
		{
			out.clear();
			if (!form.has("profile"))
			{
				return false;
			}
			const godot::Variant value = form["profile"];
			if (value.get_type() == godot::Variant::PACKED_VECTOR3_ARRAY)
			{
				const godot::PackedVector3Array packed = value;
				for (int64_t i = 0; i < packed.size(); ++i)
				{
					out.push_back(packed[i]);
				}
				return !out.empty();
			}
			if (value.get_type() == godot::Variant::ARRAY)
			{
				const godot::Array array = value;
				for (int64_t i = 0; i < array.size(); ++i)
				{
					const godot::Variant entry = array[i];
					if (entry.get_type() == godot::Variant::VECTOR3)
					{
						out.push_back(entry);
					}
					else if (entry.get_type() == godot::Variant::ARRAY)
					{
						const godot::Array coords = entry;
						if (coords.size() >= 3)
						{
							out.push_back(Vector3(static_cast<float>(coords[0]), static_cast<float>(coords[1]), static_cast<float>(coords[2])));
						}
					}
				}
				return !out.empty();
			}
			return false;
		}

		std::vector<CsgPolygon> form_polygons(const godot::Dictionary &form)
		{
			const std::string kind = read_string(form, "kind", "box");
			std::vector<CsgPolygon> polygons;
			if (kind == "profile")
			{
				const Vector3 normal = read_vec(form, "normal", Vector3(0, 1, 0));
				const float depth = read_float(form, "depth", 0.4f);
				std::vector<Vector3> raw;
				if (read_profile_points(form, raw) && normal.length_squared() >= 1.0e-8f)
				{
					const std::string op = read_string(form, "op", "add");
					const float signed_depth = op == "subtract" ? -std::abs(depth) : std::abs(depth);
					polygons = csg_make_profile_prism(raw, normal.normalized(), signed_depth, "surface");
				}
			}
			else if (kind == "prism")
			{
				Vector3 size = read_vec(form, "size", Vector3(1, 1, 1));
				size.x = std::max(0.02f, std::abs(size.x));
				size.y = std::max(0.02f, std::abs(size.y));
				size.z = std::max(0.02f, std::abs(size.z));
				const int sides = std::clamp(static_cast<int>(read_float(form, "sides", 6.0f)), 3, 12);
				std::vector<Vector3> profile;
				profile.reserve(static_cast<std::size_t>(sides));
				for (int i = 0; i < sides; ++i)
				{
					const float angle = static_cast<float>(i) * (2.0f * kPi / static_cast<float>(sides));
					profile.push_back({std::cos(angle) * size.x * 0.5f, 0.0f, std::sin(angle) * size.z * 0.5f});
				}
				polygons = csg_make_prism(profile, Vector3(0, 1, 0), size.y, "surface");
				transform_polygons(polygons, Vector3(0, -size.y * 0.5f, 0), Vector3(0, 0, 0));
			}
			else
			{
				Vector3 size = read_vec(form, "size", Vector3(1, 1, 1));
				size.x = std::max(0.02f, std::abs(size.x));
				size.y = std::max(0.02f, std::abs(size.y));
				size.z = std::max(0.02f, std::abs(size.z));
				polygons = csg_make_box(-size * 0.5f, size * 0.5f, "surface", "surface", "surface");
			}
			transform_polygons(polygons, read_vec(form, "position"), read_vec(form, "rotation"));
			return polygons;
		}

		struct FaceFrame
		{
			Vector3 u_axis{1, 0, 0};
			Vector3 v_axis{0, 0, 1};
			float min_u = 0.0f;
			float min_v = 0.0f;
			float width = 1.0f;
			float height = 1.0f;
		};

		struct FaceRect
		{
			int x = 0;
			int y = 0;
			int w = 1;
			int h = 1;
		};

		struct AtlasPacking
		{
			int texture_size = 512;
			int gutter = 2;
			float pixels_per_unit = 64.0f;
			std::vector<FaceFrame> frames;
			std::vector<FaceRect> rects;
		};

		FaceFrame face_frame_for(const CsgPolygon &polygon)
		{
			FaceFrame frame;
			Vector3 n = polygon.plane.normal;
			if (!finite_vec(n) || n.length_squared() < 1.0e-8f)
			{
				n = Vector3(0, 1, 0);
			}
			n = n.normalized();
			const float ax = std::abs(n.x);
			const float ay = std::abs(n.y);
			const float az = std::abs(n.z);
			Vector3 tangent;
			if (ax <= ay && ax <= az)
			{
				tangent = Vector3(1, 0, 0);
			}
			else if (ay <= az)
			{
				tangent = Vector3(0, 1, 0);
			}
			else
			{
				tangent = Vector3(0, 0, 1);
			}
			Vector3 u = tangent - n * tangent.dot(n);
			if (u.length_squared() < 1.0e-8f)
			{
				u = Vector3(1, 0, 0) - n * n.x;
			}
			u = u.normalized();
			const Vector3 v = n.cross(u).normalized();
			frame.u_axis = u;
			frame.v_axis = v;
			if (polygon.vertices.empty())
			{
				return frame;
			}
			float min_u = 1.0e9f;
			float min_v = 1.0e9f;
			float max_u = -1.0e9f;
			float max_v = -1.0e9f;
			for (const CsgVertex &vertex : polygon.vertices)
			{
				const float du = vertex.position.dot(u);
				const float dv = vertex.position.dot(v);
				min_u = std::min(min_u, du);
				max_u = std::max(max_u, du);
				min_v = std::min(min_v, dv);
				max_v = std::max(max_v, dv);
			}
			frame.min_u = min_u;
			frame.min_v = min_v;
			frame.width = std::max(1.0e-4f, max_u - min_u);
			frame.height = std::max(1.0e-4f, max_v - min_v);
			return frame;
		}

		AtlasPacking build_atlas_packing(const std::vector<CsgPolygon> &polygons, int requested_size, float pixels_per_unit)
		{
			AtlasPacking packing;
			const int requested = std::clamp(requested_size, 64, 2048);
			const int max_canvas = 4096;
			packing.gutter = std::max(2, requested / 256);
			const float ppu = std::max(1.0f, pixels_per_unit);
			const float base_scale = ppu * (static_cast<float>(requested) / 512.0f);
			const int count = static_cast<int>(polygons.size());
			packing.frames.resize(static_cast<std::size_t>(count));
			for (int i = 0; i < count; ++i)
			{
				packing.frames[static_cast<std::size_t>(i)] = face_frame_for(polygons[static_cast<std::size_t>(i)]);
			}
			packing.rects.assign(static_cast<std::size_t>(count), FaceRect{});
			if (count == 0)
			{
				packing.texture_size = requested;
				packing.pixels_per_unit = base_scale;
				return packing;
			}

			// Coplanar touching fragments (for example the four rectangles surrounding a
			// recessed visor opening) are packed as one logical group block while keeping
			// their relative 2D placement, so repainting a face region in the generated
			// atlas stays intuitive instead of scattering its pieces across the sheet.
			struct Group
			{
				std::vector<int> faces;
				float min_u = 0.0f;
				float min_v = 0.0f;
				float max_u = 0.0f;
				float max_v = 0.0f;
			};
			std::vector<int> parents(static_cast<std::size_t>(count));
			for (int i = 0; i < count; ++i)
			{
				parents[static_cast<std::size_t>(i)] = i;
			}
			const auto find_root = [&](int start) {
				int root = start;
				while (parents[static_cast<std::size_t>(root)] != root)
				{
					root = parents[static_cast<std::size_t>(root)];
				}
				int cursor = start;
				while (parents[static_cast<std::size_t>(cursor)] != cursor)
				{
					const int next = parents[static_cast<std::size_t>(cursor)];
					parents[static_cast<std::size_t>(cursor)] = root;
					cursor = next;
				}
				return root;
			};
			const auto union_faces = [&](int a, int b) {
				const int ra = find_root(a);
				const int rb = find_root(b);
				if (ra != rb)
				{
					parents[static_cast<std::size_t>(std::max(ra, rb))] = std::min(ra, rb);
				}
			};
			const auto touching = [](float a_min, float a_max, float b_min, float b_max) {
				return a_max >= b_min - 1.0e-4f && b_max >= a_min - 1.0e-4f;
			};
			for (int i = 0; i < count; ++i)
			{
				const CsgPolygon &pi = polygons[static_cast<std::size_t>(i)];
				const Vector3 ni = pi.plane.normal;
				const FaceFrame &fi = packing.frames[static_cast<std::size_t>(i)];
				for (int j = i + 1; j < count; ++j)
				{
					const CsgPolygon &pj = polygons[static_cast<std::size_t>(j)];
					if (pi.slot != pj.slot)
					{
						continue;
					}
					const Vector3 nj = pj.plane.normal;
					if (ni.length_squared() < 1.0e-12f || nj.length_squared() < 1.0e-12f || ni.dot(nj) < 1.0f - 1.0e-4f || std::abs(pi.plane.w - pj.plane.w) >= 1.0e-3f)
					{
						continue;
					}
					const FaceFrame &fj = packing.frames[static_cast<std::size_t>(j)];
					if (std::abs(fi.u_axis.dot(fj.u_axis)) < 0.9999f || std::abs(fi.v_axis.dot(fj.v_axis)) < 0.9999f)
					{
						continue;
					}
					const float fi_max_u = fi.min_u + fi.width;
					const float fi_max_v = fi.min_v + fi.height;
					const float fj_max_u = fj.min_u + fj.width;
					const float fj_max_v = fj.min_v + fj.height;
					const bool overlap_u = touching(fi.min_u, fi_max_u, fj.min_u, fj_max_u);
					const bool overlap_v = touching(fi.min_v, fi_max_v, fj.min_v, fj_max_v);
					const float shared_u = std::min(fi_max_u, fj_max_u) - std::max(fi.min_u, fj.min_u);
					const float shared_v = std::min(fi_max_v, fj_max_v) - std::max(fi.min_v, fj.min_v);
					// Touching along an edge (or overlapping area), not merely at a corner.
					if (overlap_u && overlap_v && (shared_u > 1.0e-4f || shared_v > 1.0e-4f))
					{
						union_faces(i, j);
					}
				}
			}
			std::vector<int> root_group(static_cast<std::size_t>(count), -1);
			std::vector<Group> groups;
			for (int i = 0; i < count; ++i)
			{
				const int root = find_root(i);
				int group_index = root_group[static_cast<std::size_t>(root)];
				const FaceFrame &frame = packing.frames[static_cast<std::size_t>(i)];
				if (group_index < 0)
				{
					group_index = static_cast<int>(groups.size());
					root_group[static_cast<std::size_t>(root)] = group_index;
					Group group;
					group.min_u = frame.min_u;
					group.min_v = frame.min_v;
					group.max_u = frame.min_u + frame.width;
					group.max_v = frame.min_v + frame.height;
					groups.push_back(std::move(group));
				}
				Group &group = groups[static_cast<std::size_t>(group_index)];
				group.faces.push_back(i);
				group.min_u = std::min(group.min_u, frame.min_u);
				group.min_v = std::min(group.min_v, frame.min_v);
				group.max_u = std::max(group.max_u, frame.min_u + frame.width);
				group.max_v = std::max(group.max_v, frame.min_v + frame.height);
			}

			const int gutter = packing.gutter;
			struct Item
			{
				int group_index = 0;
				int order = 0;
				int w = 1;
				int h = 1;
			};
			const auto group_pixel_size = [&](const Group &group, float scale, int &w, int &h) {
				if (group.faces.size() == 1)
				{
					const FaceFrame &frame = packing.frames[static_cast<std::size_t>(group.faces[0])];
					w = std::max(2, static_cast<int>(std::ceil(frame.width * scale)));
					h = std::max(2, static_cast<int>(std::ceil(frame.height * scale)));
					return;
				}
				w = std::max(2, static_cast<int>(std::ceil((group.max_u - group.min_u) * scale)));
				h = std::max(2, static_cast<int>(std::ceil((group.max_v - group.min_v) * scale)));
			};
			const auto write_group_rects = [&](const Group &group, int block_x, int block_y, int block_w, int block_h, float scale, std::vector<FaceRect> &out) {
				if (group.faces.size() == 1)
				{
					out[static_cast<std::size_t>(group.faces[0])] = FaceRect{block_x, block_y, block_w, block_h};
					return;
				}
				for (int face_index : group.faces)
				{
					const FaceFrame &frame = packing.frames[static_cast<std::size_t>(face_index)];
					int x0 = static_cast<int>(std::lround((frame.min_u - group.min_u) * scale));
					int x1 = static_cast<int>(std::lround((frame.min_u + frame.width - group.min_u) * scale));
					int y0 = static_cast<int>(std::lround((frame.min_v - group.min_v) * scale));
					int y1 = static_cast<int>(std::lround((frame.min_v + frame.height - group.min_v) * scale));
					x0 = std::clamp(x0, 0, block_w - 1);
					y0 = std::clamp(y0, 0, block_h - 1);
					x1 = std::clamp(x1, x0 + 1, block_w);
					y1 = std::clamp(y1, y0 + 1, block_h);
					out[static_cast<std::size_t>(face_index)] = FaceRect{block_x + x0, block_y + y0, x1 - x0, y1 - y0};
				}
			};
			const auto try_pack = [&](float scale, int canvas, std::vector<FaceRect> &out) -> bool {
				std::vector<Item> items;
				items.reserve(groups.size());
				for (int g = 0; g < static_cast<int>(groups.size()); ++g)
				{
					const Group &group = groups[static_cast<std::size_t>(g)];
					int w = 1;
					int h = 1;
					group_pixel_size(group, scale, w, h);
					if (w + 2 * gutter > canvas || h + 2 * gutter > canvas)
					{
						return false;
					}
					items.push_back({g, group.faces[0], w, h});
				}
				std::sort(items.begin(), items.end(), [](const Item &a, const Item &b) {
					if (a.h != b.h)
					{
						return a.h > b.h;
					}
					if (a.w != b.w)
					{
						return a.w > b.w;
					}
					return a.order < b.order;
				});
				out.assign(static_cast<std::size_t>(count), FaceRect{});
				int x = gutter;
				int y = gutter;
				int row_height = 0;
				for (const Item &item : items)
				{
					if (x + item.w + gutter > canvas)
					{
						x = gutter;
						y += row_height + gutter;
						row_height = 0;
					}
					if (y + item.h + gutter > canvas)
					{
						return false;
					}
					write_group_rects(groups[static_cast<std::size_t>(item.group_index)], x, y, item.w, item.h, scale, out);
					x += item.w + gutter;
					row_height = std::max(row_height, item.h);
				}
				return true;
			};
			int canvas = requested;
			float scale = base_scale;
			std::vector<FaceRect> rects;
			bool packed = false;
			for (int attempt = 0; attempt < 64; ++attempt)
			{
				if (try_pack(scale, canvas, rects))
				{
					packed = true;
					break;
				}
				if (canvas < max_canvas)
				{
					canvas = std::min(max_canvas, canvas * 2);
					continue;
				}
				double needed = 0.0;
				for (const Group &group : groups)
				{
					int w = 1;
					int h = 1;
					group_pixel_size(group, scale, w, h);
					needed += (static_cast<double>(w) + gutter) * (static_cast<double>(h) + gutter);
				}
				const double usable = std::max(1.0, static_cast<double>(max_canvas - 2 * gutter));
				const double available = usable * usable;
				const double factor = std::clamp(std::sqrt(available / std::max(1.0, needed)) * 0.90, 0.05, 0.98);
				scale *= static_cast<float>(factor);
				if (scale < 0.05f)
				{
					break;
				}
			}
			if (!packed)
			{
				scale = 0.05f;
				canvas = max_canvas;
				try_pack(scale, canvas, rects);
			}
			packing.texture_size = canvas;
			packing.pixels_per_unit = scale / (static_cast<float>(requested) / 512.0f);
			packing.rects = rects;
			return packing;
		}

		Vector2 packed_face_uv(const FaceFrame &frame, const FaceRect &rect, const Vector3 &position, int texture_size)
		{
			const float u = std::clamp((position.dot(frame.u_axis) - frame.min_u) / std::max(1.0e-5f, frame.width), 0.0f, 1.0f);
			const float v = std::clamp((position.dot(frame.v_axis) - frame.min_v) / std::max(1.0e-5f, frame.height), 0.0f, 1.0f);
			const float px = static_cast<float>(rect.x) + u * static_cast<float>(rect.w);
			const float py = static_cast<float>(rect.y) + v * static_cast<float>(rect.h);
			const float inv = 1.0f / static_cast<float>(std::max(1, texture_size));
			return {px * inv, py * inv};
		}

		bool part_plane_basis(const Vector3 &normal, Vector3 &u, Vector3 &v)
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

		double part_loop_signed_area2(const std::vector<Vector2> &poly)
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

		// Merge coplanar connected CSG fragments of a baked part into maximal simple planar
		// faces (rectangles/L-shapes) before packing the texture atlas, instead of keeping
		// every BSP-split sliver as its own face. Groups with holes or ambiguous boundaries
		// safely fall back to their original fragments.
		std::vector<CsgPolygon> merge_coplanar_part_faces(const std::vector<CsgPolygon> &polygons)
		{
			struct Group
			{
				Vector3 normal{0, 1, 0};
				float w = 0.0f;
				std::string slot;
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
					if (group.slot == polygon.slot && group.normal.dot(n) > 1.0f - 1.0e-4f && std::abs(group.w - polygon.plane.w) < 1.0e-3f)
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
					group.polygons.push_back(&polygon);
					groups.push_back(std::move(group));
				}
			}
			std::vector<CsgPolygon> result;
			for (const Group &group : groups)
			{
				const auto append_original = [&]() {
					for (const CsgPolygon *polygon : group.polygons)
					{
						result.push_back(*polygon);
					}
				};
				if (group.polygons.size() == 1)
				{
					append_original();
					continue;
				}
				Vector3 u;
				Vector3 v;
				if (!part_plane_basis(group.normal, u, v))
				{
					append_original();
					continue;
				}
				const Vector3 origin = group.polygons[0]->vertices[0].position;
				struct UniqueVertex
				{
					Vector3 p3;
					Vector2 p2;
				};
				std::vector<UniqueVertex> vertices;
				const auto add_vertex = [&](const Vector3 &position) -> int {
					for (int i = 0; i < static_cast<int>(vertices.size()); ++i)
					{
						if ((vertices[static_cast<std::size_t>(i)].p3 - position).length_squared() < 2.0e-7f)
						{
							return i;
						}
					}
					const Vector3 delta = position - origin;
					vertices.push_back({position, Vector2(delta.dot(u), delta.dot(v))});
					return static_cast<int>(vertices.size()) - 1;
				};
				std::vector<std::vector<int>> polygon_ids;
				bool group_ok = true;
				for (const CsgPolygon *polygon : group.polygons)
				{
					std::vector<int> ids;
					ids.reserve(polygon->vertices.size());
					for (const CsgVertex &vertex : polygon->vertices)
					{
						ids.push_back(add_vertex(vertex.position));
					}
					std::vector<Vector2> pts;
					pts.reserve(ids.size());
					for (int id : ids)
					{
						pts.push_back(vertices[static_cast<std::size_t>(id)].p2);
					}
					const double area = part_loop_signed_area2(pts);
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
				if (!group_ok)
				{
					append_original();
					continue;
				}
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
					append_original();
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
					int from = 0;
					int to = 0;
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
					append_original();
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
						int chosen = -1;
						float best_delta = -1.0f;
						const Vector2 incoming = vertices[static_cast<std::size_t>(prev)].p2 - vertices[static_cast<std::size_t>(cur)].p2;
						for (int edge_index : outgoing[cur])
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
				if (!group_ok || raw_loops.empty())
				{
					append_original();
					continue;
				}
				std::vector<CsgPolygon> merged;
				bool merged_ok = true;
				for (std::vector<int> &loop : raw_loops)
				{
					// Simplify collinear boundary vertices.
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
							loop.erase(loop.begin() + static_cast<std::ptrdiff_t>(i));
							removed = true;
							break;
						}
					}
					if (loop.size() < 3)
					{
						merged_ok = false;
						break;
					}
					std::vector<Vector2> pts;
					pts.reserve(loop.size());
					for (int id : loop)
					{
						pts.push_back(vertices[static_cast<std::size_t>(id)].p2);
					}
					if (part_loop_signed_area2(pts) <= 1.0e-6)
					{
						// Hole loop (clockwise): fall back to original fragments for safety.
						merged_ok = false;
						break;
					}
					CsgPolygon face;
					face.slot = group.slot;
					face.plane.normal = group.normal;
					face.plane.w = group.w;
					face.vertices.reserve(loop.size());
					for (int id : loop)
					{
						face.vertices.push_back({vertices[static_cast<std::size_t>(id)].p3, Vector2(0, 0)});
					}
					std::vector<std::array<int32_t, 3>> tris;
					if (!csg_polygon_triangulate_indices(face.vertices, face.plane.normal, tris))
					{
						merged_ok = false;
						break;
					}
					merged.push_back(std::move(face));
				}
				if (!merged_ok || merged.empty())
				{
					append_original();
				}
				else
				{
					for (CsgPolygon &face : merged)
					{
						result.push_back(std::move(face));
					}
				}
			}
			return result;
		}

		float face_shade(const Vector3 &normal)
		{
			const float top = std::clamp(normal.y, -1.0f, 1.0f) * 0.5f + 0.5f;
			const float side = std::abs(normal.x) * 0.5f + std::abs(normal.z) * 0.5f;
			return 0.80f + top * 0.22f - side * 0.04f;
		}
	}

	// ==================================================================
	// VoxelModelPart
	// ==================================================================

	void VoxelModelPart::_bind_methods()
	{
		godot::ClassDB::bind_method(godot::D_METHOD("set_part_id", "id"), &VoxelModelPart::set_part_id);
		godot::ClassDB::bind_method(godot::D_METHOD("get_part_id"), &VoxelModelPart::get_part_id);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::STRING, "part_id"), "set_part_id", "get_part_id");

		godot::ClassDB::bind_method(godot::D_METHOD("set_part_name", "name"), &VoxelModelPart::set_part_name);
		godot::ClassDB::bind_method(godot::D_METHOD("get_part_name"), &VoxelModelPart::get_part_name);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::STRING, "part_name"), "set_part_name", "get_part_name");

		godot::ClassDB::bind_method(godot::D_METHOD("set_forms", "forms"), &VoxelModelPart::set_forms);
		godot::ClassDB::bind_method(godot::D_METHOD("get_forms"), &VoxelModelPart::get_forms);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::ARRAY, "forms"), "set_forms", "get_forms");

		godot::ClassDB::bind_method(godot::D_METHOD("set_slots", "slots"), &VoxelModelPart::set_slots);
		godot::ClassDB::bind_method(godot::D_METHOD("get_slots"), &VoxelModelPart::get_slots);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::ARRAY, "slots"), "set_slots", "get_slots");

		godot::ClassDB::bind_method(godot::D_METHOD("set_texture", "texture"), &VoxelModelPart::set_texture);
		godot::ClassDB::bind_method(godot::D_METHOD("get_texture"), &VoxelModelPart::get_texture);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::OBJECT, "texture", godot::PROPERTY_HINT_RESOURCE_TYPE, "Texture2D"), "set_texture", "get_texture");

		godot::ClassDB::bind_method(godot::D_METHOD("set_base_color", "color"), &VoxelModelPart::set_base_color);
		godot::ClassDB::bind_method(godot::D_METHOD("get_base_color"), &VoxelModelPart::get_base_color);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::COLOR, "base_color"), "set_base_color", "get_base_color");

		godot::ClassDB::bind_method(godot::D_METHOD("set_pixels_per_unit", "pixels_per_unit"), &VoxelModelPart::set_pixels_per_unit);
		godot::ClassDB::bind_method(godot::D_METHOD("get_pixels_per_unit"), &VoxelModelPart::get_pixels_per_unit);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::FLOAT, "pixels_per_unit"), "set_pixels_per_unit", "get_pixels_per_unit");

		godot::ClassDB::bind_method(godot::D_METHOD("validate"), &VoxelModelPart::validate);
		godot::ClassDB::bind_method(godot::D_METHOD("build_mesh"), &VoxelModelPart::build_mesh);
		godot::ClassDB::bind_method(godot::D_METHOD("generate_texture", "size"), &VoxelModelPart::generate_texture, DEFVAL(512));
		godot::ClassDB::bind_method(godot::D_METHOD("get_bake_info"), &VoxelModelPart::get_bake_info);
		godot::ClassDB::bind_method(godot::D_METHOD("get_baked_faces"), &VoxelModelPart::get_baked_faces);
		godot::ClassDB::bind_method(godot::D_METHOD("get_slot_position", "slot_name"), &VoxelModelPart::get_slot_position);
		godot::ClassDB::bind_method(godot::D_METHOD("get_slot_rotation", "slot_name"), &VoxelModelPart::get_slot_rotation);
	}

	void VoxelModelPart::set_part_id(const godot::String &id) { _part_id = id; }
	godot::String VoxelModelPart::get_part_id() const { return _part_id; }
	void VoxelModelPart::set_part_name(const godot::String &name) { _part_name = name; }
	godot::String VoxelModelPart::get_part_name() const { return _part_name; }
	void VoxelModelPart::set_forms(const godot::Array &forms) { _forms = forms.duplicate(true); }
	godot::Array VoxelModelPart::get_forms() const { return _forms.duplicate(true); }
	void VoxelModelPart::set_slots(const godot::Array &slots) { _slots = slots.duplicate(true); }
	godot::Array VoxelModelPart::get_slots() const { return _slots.duplicate(true); }
	void VoxelModelPart::set_texture(const godot::Ref<godot::Texture2D> &texture) { _texture = texture; }
	godot::Ref<godot::Texture2D> VoxelModelPart::get_texture() const { return _texture; }
	void VoxelModelPart::set_base_color(const godot::Color &color) { _base_color = color; }
	godot::Color VoxelModelPart::get_base_color() const { return _base_color; }
	void VoxelModelPart::set_pixels_per_unit(float pixels_per_unit)
	{
		if (std::isfinite(pixels_per_unit))
		{
			_pixels_per_unit = std::clamp(pixels_per_unit, 4.0f, 512.0f);
		}
	}
	float VoxelModelPart::get_pixels_per_unit() const { return _pixels_per_unit; }

	std::vector<CsgPolygon> VoxelModelPart::_bake_polygons() const
	{
		std::vector<CsgPolygon> current;
		const int64_t count = std::min<int64_t>(_forms.size(), 64);
		for (int64_t i = 0; i < count; ++i)
		{
			if (_forms[i].get_type() != godot::Variant::DICTIONARY)
			{
				continue;
			}
			const godot::Dictionary form = _forms[i];
			const std::string op = read_string(form, "op", "add");
			std::vector<CsgPolygon> polygons = form_polygons(form);
			if (polygons.empty())
			{
				continue;
			}
			if (op == "subtract")
			{
				if (!current.empty())
				{
					current = csg_subtract(current, polygons);
				}
			}
			else
			{
				current = current.empty() ? std::move(polygons) : csg_union(current, polygons);
			}
			current = csg_cleanup(current);
		}
		return merge_coplanar_part_faces(current);
	}

	godot::Array VoxelModelPart::validate() const
	{
		godot::Array errors;
		if (_forms.is_empty())
		{
			errors.push_back("La partie ne contient aucune forme.");
			return errors;
		}
		if (_forms.size() > 64)
		{
			errors.push_back("La partie dépasse la limite de 64 formes.");
		}
		if (!std::isfinite(_pixels_per_unit) || _pixels_per_unit <= 0.0f)
		{
			errors.push_back("Le nombre de pixels par unité est invalide.");
		}
		int add_count = 0;
		for (int64_t i = 0; i < _forms.size(); ++i)
		{
			if (_forms[i].get_type() != godot::Variant::DICTIONARY)
			{
				errors.push_back("Forme " + godot::String::num_int64(i + 1) + " : dictionnaire attendu.");
				continue;
			}
			const godot::Dictionary form = _forms[i];
			const std::string op = read_string(form, "op", "add");
			const std::string kind = read_string(form, "kind", "box");
			if (op != "add" && op != "subtract")
			{
				errors.push_back("Forme " + godot::String::num_int64(i + 1) + " : opération inconnue.");
			}
			if (op == "add")
			{
				++add_count;
			}
			if (kind != "box" && kind != "prism" && kind != "profile")
			{
				errors.push_back("Forme " + godot::String::num_int64(i + 1) + " : type inconnu.");
			}
			if (kind == "profile")
			{
				const Vector3 normal = read_vec(form, "normal", Vector3(0, 1, 0));
				const float depth = read_float(form, "depth", 0.4f);
				if (!finite_vec(normal) || normal.length_squared() < 1.0e-8f)
				{
					errors.push_back("Forme " + godot::String::num_int64(i + 1) + " : normale de profil invalide.");
				}
				if (!std::isfinite(depth) || depth < 0.01f || depth > 8.0f)
				{
					errors.push_back("Forme " + godot::String::num_int64(i + 1) + " : profondeur de profil invalide.");
				}
				std::vector<Vector3> raw;
				if (!read_profile_points(form, raw))
				{
					errors.push_back("Forme " + godot::String::num_int64(i + 1) + " : profil dessiné manquant.");
				}
				else if (raw.size() < 3 || raw.size() > 64)
				{
					errors.push_back("Forme " + godot::String::num_int64(i + 1) + " : un profil exige entre 3 et 64 points.");
				}
				else
				{
					const Vector3 origin = raw[0];
					const Vector3 unit_normal = normal.length_squared() > 1.0e-8f ? normal.normalized() : Vector3(0, 1, 0);
					bool coplanar = true;
					for (const Vector3 &p : raw)
					{
						if (!finite_vec(p) || std::abs((p - origin).dot(unit_normal)) > 2.0e-3f)
						{
							coplanar = false;
							break;
						}
					}
					if (!coplanar)
					{
						errors.push_back("Forme " + godot::String::num_int64(i + 1) + " : le profil doit être coplanaire.");
					}
					else if (!csg_profile_is_valid(raw, unit_normal))
					{
						errors.push_back("Forme " + godot::String::num_int64(i + 1) + " : profil invalide (polygone simple non dégénéré attendu).");
					}
				}
			}
			else
			{
				const Vector3 size = read_vec(form, "size", Vector3(1, 1, 1));
				if (!finite_vec(size) || size.x <= 0.0f || size.y <= 0.0f || size.z <= 0.0f)
				{
					errors.push_back("Forme " + godot::String::num_int64(i + 1) + " : taille invalide.");
				}
			}
			if (!finite_vec(read_vec(form, "position")) || !finite_vec(read_vec(form, "rotation")))
			{
				errors.push_back("Forme " + godot::String::num_int64(i + 1) + " : transformation invalide.");
			}
		}
		if (add_count == 0)
		{
			errors.push_back("La partie doit contenir au moins une forme ajoutée.");
		}
		std::set<std::string> names;
		for (int64_t i = 0; i < _slots.size(); ++i)
		{
			if (_slots[i].get_type() != godot::Variant::DICTIONARY)
			{
				errors.push_back("Slot " + godot::String::num_int64(i + 1) + " : dictionnaire attendu.");
				continue;
			}
			const godot::Dictionary slot = _slots[i];
			const std::string name = read_string(slot, "name");
			if (name.empty())
			{
				errors.push_back("Slot " + godot::String::num_int64(i + 1) + " : nom manquant.");
			}
			else if (!names.insert(name).second)
			{
				errors.push_back("Slot « " + godot::String(name.c_str()) + " » : nom dupliqué.");
			}
			if (!finite_vec(read_vec(slot, "position")) || !finite_vec(read_vec(slot, "rotation")))
			{
				errors.push_back("Slot " + godot::String::num_int64(i + 1) + " : transformation invalide.");
			}
		}
		return errors;
	}

	godot::Ref<godot::ArrayMesh> VoxelModelPart::build_mesh() const
	{
		godot::Ref<godot::ArrayMesh> mesh;
		mesh.instantiate();
		const std::vector<CsgPolygon> polygons = _bake_polygons();
		if (polygons.empty())
		{
			return mesh;
		}
		const AtlasPacking layout = build_atlas_packing(polygons, 512, _pixels_per_unit);
		std::vector<Vector3> vertices;
		std::vector<Vector3> normals;
		std::vector<Vector2> uvs;
		std::vector<int32_t> indices;
		for (std::size_t p = 0; p < polygons.size(); ++p)
		{
			const CsgPolygon &polygon = polygons[p];
			if (polygon.vertices.size() < 3)
			{
				continue;
			}
			const FaceFrame &frame = layout.frames[p];
			const FaceRect &rect = layout.rects[p];
			const int32_t base = static_cast<int32_t>(vertices.size());
			for (const CsgVertex &vertex : polygon.vertices)
			{
				vertices.push_back(vertex.position);
				normals.push_back(polygon.plane.normal);
				uvs.push_back(packed_face_uv(frame, rect, vertex.position, layout.texture_size));
			}
			std::vector<std::array<int32_t, 3>> triangles;
			if (!csg_polygon_triangulate_indices(polygon.vertices, polygon.plane.normal, triangles))
			{
				for (std::size_t i = 1; i + 1 < polygon.vertices.size(); ++i)
				{
					triangles.push_back({0, static_cast<int32_t>(i), static_cast<int32_t>(i + 1)});
				}
			}
			for (const std::array<int32_t, 3> &tri : triangles)
			{
				// Godot front faces use clockwise winding: reverse the CCW triangle.
				indices.push_back(base + tri[0]);
				indices.push_back(base + tri[2]);
				indices.push_back(base + tri[1]);
			}
		}
		if (vertices.empty())
		{
			return mesh;
		}
		godot::PackedVector3Array packed_vertices;
		godot::PackedVector3Array packed_normals;
		godot::PackedVector2Array packed_uvs;
		godot::PackedColorArray packed_colors;
		godot::PackedInt32Array packed_indices;
		packed_vertices.resize(static_cast<int64_t>(vertices.size()));
		packed_normals.resize(static_cast<int64_t>(normals.size()));
		packed_uvs.resize(static_cast<int64_t>(uvs.size()));
		packed_colors.resize(static_cast<int64_t>(vertices.size()));
		packed_indices.resize(static_cast<int64_t>(indices.size()));
		for (std::size_t i = 0; i < vertices.size(); ++i)
		{
			packed_vertices[static_cast<int64_t>(i)] = vertices[i];
			packed_normals[static_cast<int64_t>(i)] = normals[i];
			packed_uvs[static_cast<int64_t>(i)] = uvs[i];
			packed_colors[static_cast<int64_t>(i)] = _base_color;
		}
		for (std::size_t i = 0; i < indices.size(); ++i)
		{
			packed_indices[static_cast<int64_t>(i)] = indices[i];
		}
		godot::Array surface;
		surface.resize(godot::Mesh::ARRAY_MAX);
		surface[godot::Mesh::ARRAY_VERTEX] = packed_vertices;
		surface[godot::Mesh::ARRAY_NORMAL] = packed_normals;
		surface[godot::Mesh::ARRAY_TEX_UV] = packed_uvs;
		surface[godot::Mesh::ARRAY_COLOR] = packed_colors;
		surface[godot::Mesh::ARRAY_INDEX] = packed_indices;
		mesh->add_surface_from_arrays(godot::Mesh::PRIMITIVE_TRIANGLES, surface);
		return mesh;
	}

	godot::Ref<godot::Image> VoxelModelPart::generate_texture(int size) const
	{
		const int requested = std::clamp(size, 64, 2048);
		const std::vector<CsgPolygon> polygons = _bake_polygons();
		const AtlasPacking layout = build_atlas_packing(polygons, requested, _pixels_per_unit);
		const int texture_size = layout.texture_size;
		godot::Ref<godot::Image> image = godot::Image::create(texture_size, texture_size, false, godot::Image::FORMAT_RGBA8);
		const godot::Color background(0.035f, 0.055f, 0.09f, 1.0f);
		image->fill(background);
		if (polygons.empty())
		{
			return image;
		}
		const int checker = std::max(2, texture_size / 32);
		for (std::size_t p = 0; p < polygons.size(); ++p)
		{
			const FaceRect &rect = layout.rects[p];
			const int x0 = rect.x;
			const int y0 = rect.y;
			const int x1 = rect.x + rect.w;
			const int y1 = rect.y + rect.h;
			const float shade = face_shade(polygons[p].plane.normal);
			godot::Color fill(
				std::clamp(_base_color.r * shade, 0.0f, 1.0f),
				std::clamp(_base_color.g * shade, 0.0f, 1.0f),
				std::clamp(_base_color.b * shade, 0.0f, 1.0f),
				1.0f);
			const godot::Color border(
				std::clamp(fill.r * 0.55f, 0.0f, 1.0f),
				std::clamp(fill.g * 0.55f, 0.0f, 1.0f),
				std::clamp(fill.b * 0.55f, 0.0f, 1.0f),
				1.0f);
			const int border_px = std::clamp(std::min(rect.w, rect.h) / 8, 1, 3);
			for (int y = y0; y < y1; ++y)
			{
				for (int x = x0; x < x1; ++x)
				{
					const bool edge = (x - x0 < border_px) || (x1 - 1 - x < border_px) || (y - y0 < border_px) || (y1 - 1 - y < border_px);
					godot::Color pixel = edge ? border : fill;
					if (!edge && ((x - x0) / checker + (y - y0) / checker) % 2 == 1)
					{
						pixel = pixel * 0.94f;
						pixel.a = 1.0f;
					}
					image->set_pixel(x, y, pixel);
				}
			}
		}
		return image;
	}

	godot::Dictionary VoxelModelPart::get_bake_info() const
	{
		const std::vector<CsgPolygon> polygons = _bake_polygons();
		const AtlasPacking layout = build_atlas_packing(polygons, 512, _pixels_per_unit);
		int triangles = 0;
		Vector3 min_point(1.0e9f, 1.0e9f, 1.0e9f);
		Vector3 max_point(-1.0e9f, -1.0e9f, -1.0e9f);
		for (const CsgPolygon &polygon : polygons)
		{
			if (polygon.vertices.size() >= 3)
			{
				triangles += static_cast<int>(polygon.vertices.size()) - 2;
			}
			for (const CsgVertex &vertex : polygon.vertices)
			{
				min_point.x = std::min(min_point.x, vertex.position.x);
				min_point.y = std::min(min_point.y, vertex.position.y);
				min_point.z = std::min(min_point.z, vertex.position.z);
				max_point.x = std::max(max_point.x, vertex.position.x);
				max_point.y = std::max(max_point.y, vertex.position.y);
				max_point.z = std::max(max_point.z, vertex.position.z);
			}
		}
		godot::Dictionary info;
		info["polygons"] = static_cast<int>(polygons.size());
		info["triangles"] = triangles;
		info["texture_size"] = layout.texture_size;
		info["pixels_per_unit"] = layout.pixels_per_unit;
		info["requested_pixels_per_unit"] = _pixels_per_unit;
		info["slots"] = _slots.size();
		godot::Array face_rects;
		for (const FaceRect &rect : layout.rects)
		{
			face_rects.push_back(godot::Rect2i(rect.x, rect.y, rect.w, rect.h));
		}
		info["face_rects"] = face_rects;
		if (!polygons.empty())
		{
			info["bounds_size"] = max_point - min_point;
			info["bounds_min"] = min_point;
			info["bounds_max"] = max_point;
		}
		return info;
	}

	godot::Array VoxelModelPart::get_baked_faces() const
	{
		godot::Array faces;
		const std::vector<CsgPolygon> polygons = _bake_polygons();
		for (const CsgPolygon &polygon : polygons)
		{
			if (polygon.vertices.size() < 3)
			{
				continue;
			}
			godot::PackedVector3Array positions;
			positions.resize(static_cast<int64_t>(polygon.vertices.size()));
			Vector3 centroid{};
			for (std::size_t i = 0; i < polygon.vertices.size(); ++i)
			{
				positions[static_cast<int64_t>(i)] = polygon.vertices[i].position;
				centroid += polygon.vertices[i].position;
			}
			centroid /= static_cast<float>(polygon.vertices.size());
			godot::Dictionary face;
			face["positions"] = positions;
			face["normal"] = polygon.plane.normal;
			face["centroid"] = centroid;
			face["slot"] = godot::String::utf8(polygon.slot.c_str());
			faces.push_back(face);
		}
		return faces;
	}

	godot::Vector3 VoxelModelPart::get_slot_position(const godot::String &slot_name) const
	{
		for (int64_t i = 0; i < _slots.size(); ++i)
		{
			if (_slots[i].get_type() != godot::Variant::DICTIONARY)
			{
				continue;
			}
			const godot::Dictionary slot = _slots[i];
			if (read_string(slot, "name") == std::string(slot_name.utf8().get_data()))
			{
				return read_vec(slot, "position");
			}
		}
		return {};
	}

	godot::Vector3 VoxelModelPart::get_slot_rotation(const godot::String &slot_name) const
	{
		for (int64_t i = 0; i < _slots.size(); ++i)
		{
			if (_slots[i].get_type() != godot::Variant::DICTIONARY)
			{
				continue;
			}
			const godot::Dictionary slot = _slots[i];
			if (read_string(slot, "name") == std::string(slot_name.utf8().get_data()))
			{
				return read_vec(slot, "rotation");
			}
		}
		return {};
	}

	// ==================================================================
	// VoxelModel
	// ==================================================================

	void VoxelModel::_bind_methods()
	{
		godot::ClassDB::bind_method(godot::D_METHOD("set_model_id", "id"), &VoxelModel::set_model_id);
		godot::ClassDB::bind_method(godot::D_METHOD("get_model_id"), &VoxelModel::get_model_id);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::STRING, "model_id"), "set_model_id", "get_model_id");

		godot::ClassDB::bind_method(godot::D_METHOD("set_model_name", "name"), &VoxelModel::set_model_name);
		godot::ClassDB::bind_method(godot::D_METHOD("get_model_name"), &VoxelModel::get_model_name);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::STRING, "model_name"), "set_model_name", "get_model_name");

		godot::ClassDB::bind_method(godot::D_METHOD("set_nodes", "nodes"), &VoxelModel::set_nodes);
		godot::ClassDB::bind_method(godot::D_METHOD("get_nodes"), &VoxelModel::get_nodes);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::ARRAY, "nodes"), "set_nodes", "get_nodes");

		godot::ClassDB::bind_method(godot::D_METHOD("validate"), &VoxelModel::validate);
	}

	void VoxelModel::set_model_id(const godot::String &id) { _model_id = id; }
	godot::String VoxelModel::get_model_id() const { return _model_id; }
	void VoxelModel::set_model_name(const godot::String &name) { _model_name = name; }
	godot::String VoxelModel::get_model_name() const { return _model_name; }
	void VoxelModel::set_nodes(const godot::Array &nodes) { _nodes = nodes.duplicate(true); }
	godot::Array VoxelModel::get_nodes() const { return _nodes.duplicate(true); }

	godot::Array VoxelModel::validate() const
	{
		godot::Array errors;
		if (_nodes.is_empty())
		{
			errors.push_back("Le modèle ne contient aucun nœud.");
			return errors;
		}
		std::set<std::string> names;
		int roots = 0;
		for (int64_t i = 0; i < _nodes.size(); ++i)
		{
			if (_nodes[i].get_type() != godot::Variant::DICTIONARY)
			{
				errors.push_back("Nœud " + godot::String::num_int64(i + 1) + " : dictionnaire attendu.");
				continue;
			}
			const godot::Dictionary node = _nodes[i];
			const std::string name = read_string(node, "name");
			if (name.empty())
			{
				errors.push_back("Nœud " + godot::String::num_int64(i + 1) + " : nom manquant.");
			}
			else if (!names.insert(name).second)
			{
				errors.push_back("Nœud « " + godot::String(name.c_str()) + " » : nom dupliqué.");
			}
			if (read_string(node, "part_id").empty())
			{
				errors.push_back("Nœud " + godot::String::num_int64(i + 1) + " : partie manquante.");
			}
			const int parent = static_cast<int>(read_float(node, "parent", -1.0f));
			if (parent < 0)
			{
				++roots;
			}
			else
			{
				if (parent >= _nodes.size() || parent == i)
				{
					errors.push_back("Nœud " + godot::String::num_int64(i + 1) + " : parent invalide.");
				}
				if (read_string(node, "slot").empty())
				{
					errors.push_back("Nœud " + godot::String::num_int64(i + 1) + " : slot d'articulation manquant.");
				}
			}
			const Vector3 scale = read_vec(node, "scale", Vector3(1, 1, 1));
			if (!finite_vec(read_vec(node, "position")) || !finite_vec(read_vec(node, "rotation")) || !finite_vec(scale) || scale.x <= 0.0f || scale.y <= 0.0f || scale.z <= 0.0f)
			{
				errors.push_back("Nœud " + godot::String::num_int64(i + 1) + " : transformation invalide.");
			}
		}
		if (roots != 1)
		{
			errors.push_back("Le modèle doit avoir exactement un nœud racine.");
		}
		for (int64_t i = 0; i < _nodes.size(); ++i)
		{
			if (_nodes[i].get_type() != godot::Variant::DICTIONARY)
			{
				continue;
			}
			int cursor = static_cast<int>(read_float(_nodes[i], "parent", -1.0f));
			int hops = 0;
			while (cursor >= 0 && cursor < _nodes.size() && hops < _nodes.size())
			{
				if (cursor == i)
				{
					errors.push_back("Nœud " + godot::String::num_int64(i + 1) + " : cycle de parenté.");
					break;
				}
				if (_nodes[cursor].get_type() != godot::Variant::DICTIONARY)
				{
					break;
				}
				cursor = static_cast<int>(read_float(_nodes[cursor], "parent", -1.0f));
				++hops;
			}
		}
		return errors;
	}

	// ==================================================================
	// VoxelAnimation
	// ==================================================================

	void VoxelAnimation::_bind_methods()
	{
		godot::ClassDB::bind_method(godot::D_METHOD("set_animation_id", "id"), &VoxelAnimation::set_animation_id);
		godot::ClassDB::bind_method(godot::D_METHOD("get_animation_id"), &VoxelAnimation::get_animation_id);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::STRING, "animation_id"), "set_animation_id", "get_animation_id");

		godot::ClassDB::bind_method(godot::D_METHOD("set_animation_name", "name"), &VoxelAnimation::set_animation_name);
		godot::ClassDB::bind_method(godot::D_METHOD("get_animation_name"), &VoxelAnimation::get_animation_name);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::STRING, "animation_name"), "set_animation_name", "get_animation_name");

		godot::ClassDB::bind_method(godot::D_METHOD("set_model_id", "id"), &VoxelAnimation::set_model_id);
		godot::ClassDB::bind_method(godot::D_METHOD("get_model_id"), &VoxelAnimation::get_model_id);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::STRING, "model_id"), "set_model_id", "get_model_id");

		godot::ClassDB::bind_method(godot::D_METHOD("set_duration", "duration"), &VoxelAnimation::set_duration);
		godot::ClassDB::bind_method(godot::D_METHOD("get_duration"), &VoxelAnimation::get_duration);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::FLOAT, "duration"), "set_duration", "get_duration");

		godot::ClassDB::bind_method(godot::D_METHOD("set_loop", "loop"), &VoxelAnimation::set_loop);
		godot::ClassDB::bind_method(godot::D_METHOD("get_loop"), &VoxelAnimation::get_loop);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::BOOL, "loop"), "set_loop", "get_loop");

		godot::ClassDB::bind_method(godot::D_METHOD("set_tracks", "tracks"), &VoxelAnimation::set_tracks);
		godot::ClassDB::bind_method(godot::D_METHOD("get_tracks"), &VoxelAnimation::get_tracks);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::ARRAY, "tracks"), "set_tracks", "get_tracks");

		godot::ClassDB::bind_method(godot::D_METHOD("validate"), &VoxelAnimation::validate);
	}

	void VoxelAnimation::set_animation_id(const godot::String &id) { _animation_id = id; }
	godot::String VoxelAnimation::get_animation_id() const { return _animation_id; }
	void VoxelAnimation::set_animation_name(const godot::String &name) { _animation_name = name; }
	godot::String VoxelAnimation::get_animation_name() const { return _animation_name; }
	void VoxelAnimation::set_model_id(const godot::String &id) { _model_id = id; }
	godot::String VoxelAnimation::get_model_id() const { return _model_id; }
	void VoxelAnimation::set_duration(float duration) { _duration = duration; }
	float VoxelAnimation::get_duration() const { return _duration; }
	void VoxelAnimation::set_loop(bool loop) { _loop = loop; }
	bool VoxelAnimation::get_loop() const { return _loop; }
	void VoxelAnimation::set_tracks(const godot::Array &tracks) { _tracks = tracks.duplicate(true); }
	godot::Array VoxelAnimation::get_tracks() const { return _tracks.duplicate(true); }

	godot::Array VoxelAnimation::validate() const
	{
		godot::Array errors;
		if (!std::isfinite(_duration) || _duration <= 0.0f)
		{
			errors.push_back("La durée de l'animation doit être positive.");
		}
		if (_tracks.is_empty())
		{
			errors.push_back("L'animation ne contient aucune piste.");
			return errors;
		}
		for (int64_t t = 0; t < _tracks.size(); ++t)
		{
			if (_tracks[t].get_type() != godot::Variant::DICTIONARY)
			{
				errors.push_back("Piste " + godot::String::num_int64(t + 1) + " : dictionnaire attendu.");
				continue;
			}
			const godot::Dictionary track = _tracks[t];
			const std::string target = read_string(track, "target", "rotation");
			if (target != "rotation" && target != "translation" && target != "scale")
			{
				errors.push_back("Piste " + godot::String::num_int64(t + 1) + " : cible inconnue.");
			}
			if (read_string(track, "node").empty())
			{
				errors.push_back("Piste " + godot::String::num_int64(t + 1) + " : nœud manquant.");
			}
			if (target == "rotation" && read_string(track, "slot").empty())
			{
				errors.push_back("Piste " + godot::String::num_int64(t + 1) + " : slot d'articulation manquant pour la rotation.");
			}
			if (!track.has("keys") || godot::Array(track["keys"]).is_empty())
			{
				errors.push_back("Piste " + godot::String::num_int64(t + 1) + " : aucune clé.");
				continue;
			}
			const godot::Array keys = track["keys"];
			for (int64_t k = 0; k < keys.size(); ++k)
			{
				if (keys[k].get_type() != godot::Variant::DICTIONARY)
				{
					errors.push_back("Piste " + godot::String::num_int64(t + 1) + ", clé " + godot::String::num_int64(k + 1) + " : dictionnaire attendu.");
					continue;
				}
				const godot::Dictionary key = keys[k];
				const float time = read_float(key, "time", 0.0f);
				if (!std::isfinite(time) || time < 0.0f)
				{
					errors.push_back("Piste " + godot::String::num_int64(t + 1) + ", clé " + godot::String::num_int64(k + 1) + " : temps invalide.");
				}
				const Vector3 value = read_vec(key, "value", Vector3(0, 0, 0));
				if (!finite_vec(value))
				{
					errors.push_back("Piste " + godot::String::num_int64(t + 1) + ", clé " + godot::String::num_int64(k + 1) + " : valeur invalide.");
				}
				const std::string interpolation = read_string(key, "interpolation", "linear");
				if (interpolation != "linear" && interpolation != "step" && interpolation != "quadratic" && interpolation != "cubic" && interpolation != "logarithmic")
				{
					errors.push_back("Piste " + godot::String::num_int64(t + 1) + ", clé " + godot::String::num_int64(k + 1) + " : interpolation inconnue.");
				}
			}
		}
		return errors;
	}
}
