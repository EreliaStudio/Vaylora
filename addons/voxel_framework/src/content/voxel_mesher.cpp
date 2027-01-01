#include "voxel_mesher.hpp"

#include <algorithm>
#include <cmath>
#include <utility>

#include <godot_cpp/variant/string.hpp>

namespace vx
{
	namespace
	{
		void append_polygon_triangles(std::vector<MeshVertex> &out, const ShapePolygon &polygon)
		{
			const auto &vertices = polygon.vertices;
			if (vertices.size() < 3)
			{
				return;
			}
			for (std::size_t i = 1; i + 1 < vertices.size(); ++i)
			{
				// Clockwise winding for Godot front faces.
				out.push_back(vertices[0]);
				out.push_back(vertices[i + 1]);
				out.push_back(vertices[i]);
			}
		}

		void append_translated(std::vector<MeshVertex> &out, const std::vector<MeshVertex> &src, const Vector3 &origin)
		{
			if (src.empty())
			{
				return;
			}
			const std::size_t offset = out.size();
			out.resize(offset + src.size());
			for (std::size_t i = 0; i < src.size(); ++i)
			{
				MeshVertex vertex = src[i];
				vertex.position.x += origin.x;
				vertex.position.y += origin.y;
				vertex.position.z += origin.z;
				out[offset + i] = vertex;
			}
		}

		void append_occlusion(std::vector<MeshVertex> &out, const OcclusionResult &result, const Vector3 &origin)
		{
			for (const OcclusionTriangle &triangle : result.triangles)
			{
				MeshVertex a = triangle.a;
				MeshVertex b = triangle.b;
				MeshVertex c = triangle.c;
				a.position.x += origin.x;
				a.position.y += origin.y;
				a.position.z += origin.z;
				b.position.x += origin.x;
				b.position.y += origin.y;
				b.position.z += origin.z;
				c.position.x += origin.x;
				c.position.y += origin.y;
				c.position.z += origin.z;
				out.push_back(a);
				out.push_back(b);
				out.push_back(c);
			}
		}

		[[nodiscard]] Vector2 face_coords(const Vector3 &point, int direction) noexcept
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

		[[nodiscard]] bool polygons_cover_full_face(const std::vector<ShapePolygon> &polygons, int direction) noexcept
		{
			if (polygons.size() != 1 || polygons[0].vertices.size() != 4)
			{
				return false;
			}
			// A full boundary polygon only occludes when it faces outward along its
			// boundary direction (inward-wound boundary polygons never short-circuit).
			if (polygons[0].normal.dot(direction_info(direction).normal) <= 0.5f)
			{
				return false;
			}
			constexpr float tolerance = 1.0e-4f;
			static constexpr float corners[4][2] = {{0.0f, 0.0f}, {1.0f, 0.0f}, {1.0f, 1.0f}, {0.0f, 1.0f}};
			unsigned mask = 0;
			for (const MeshVertex &vertex : polygons[0].vertices)
			{
				const Vector2 uv = face_coords(vertex.position, direction);
				int matched = -1;
				for (int corner = 0; corner < 4; ++corner)
				{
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
			return mask == 15u;
		}
	}

	godot::Dictionary mesh_stats_to_dict(const MeshStats &stats)
	{
		godot::Dictionary result;
		result["cells"] = static_cast<int64_t>(stats.cells);
		result["occupied_cells"] = static_cast<int64_t>(stats.occupied_cells);
		result["outer_faces_emitted"] = static_cast<int64_t>(stats.outer_faces_emitted);
		result["outer_faces_clipped"] = static_cast<int64_t>(stats.outer_faces_clipped);
		result["outer_faces_fully_occluded"] = static_cast<int64_t>(stats.outer_faces_fully_occluded);
		result["inner_emitted"] = static_cast<int64_t>(stats.inner_emitted);
		result["inner_skipped_closed"] = static_cast<int64_t>(stats.inner_skipped_closed);
		result["isolated_cells"] = static_cast<int64_t>(stats.isolated_cells);
		result["occlusion_local_hits"] = static_cast<int64_t>(stats.occlusion_local_hits);
		result["template_builds"] = static_cast<int64_t>(stats.template_builds);
		result["triangles"] = static_cast<int64_t>(stats.triangles);
		result["surfaces"] = static_cast<int64_t>(stats.surfaces);
		result["alpha_blend_triangles"] = static_cast<int64_t>(stats.alpha_blend_triangles);
		return result;
	}

	Mesher::Mesher(MeshSpecPtr spec, std::shared_ptr<OcclusionCache> cache, float tolerance) :
		_spec(std::move(spec)),
		_cache(std::move(cache)),
		_tolerance(tolerance)
	{
		if (!_cache)
		{
			_cache = std::make_shared<OcclusionCache>();
		}
		if (_spec)
		{
			_templates.resize(_spec->shapes.size());
		}
	}

	Mesher::CellTemplate &Mesher::_get_template(const ShapeDefinition &shape, std::uint8_t orientation, MeshStats *stats)
	{
		auto &slot = _templates[shape.index][orientation & 7u];
		if (!slot.has_value())
		{
			CellTemplate entry;
			const OrientedShape &oriented = shape.orientations[orientation & 7u];
			entry.shape = &oriented;
			entry.shape_index = shape.index;
			entry.orientation = orientation & 7u;
			entry.has_inner = oriented.has_inner;
			entry.is_full_cube = oriented.is_full_cube;
			entry.alpha_blend = shape.alpha_blend;
			entry.render_group = shape.render_group;
			entry.fully_occludes.fill(-1);
			for (int direction = 0; direction < kDirectionCount; ++direction)
			{
				const std::size_t d = static_cast<std::size_t>(direction);
				entry.has_outer[d] = oriented.has_outer[d];
				entry.full_face[d] = oriented.is_full_cube || polygons_cover_full_face(oriented.outer[d], direction);
				for (const ShapePolygon &polygon : oriented.outer[d])
				{
					append_polygon_triangles(entry.outer[d], polygon);
				}
			}
			for (const ShapePolygon &polygon : oriented.inner)
			{
				append_polygon_triangles(entry.inner, polygon);
			}
			entry.has_geometry = entry.has_inner || entry.is_full_cube;
			for (int d = 0; d < kDirectionCount && !entry.has_geometry; ++d)
			{
				entry.has_geometry = entry.has_outer[static_cast<std::size_t>(d)];
			}
			slot.emplace(std::move(entry));
			if (stats != nullptr)
			{
				stats->template_builds += 1;
			}
		}
		return *slot;
	}

	const Mesher::CellTemplate *Mesher::_neighbour_template(
		const NeighbourVolumes &neighbours,
		int x,
		int y,
		int z,
		int direction,
		MeshStats *stats)
	{
		const VolumePtr &neighbour = neighbours.volumes[static_cast<std::size_t>(direction)];
		if (!neighbour || neighbour->ids.empty())
		{
			return nullptr;
		}
		int lx = x;
		int ly = y;
		int lz = z;
		switch (direction)
		{
		case DirPx:
			lx = 0;
			break;
		case DirNx:
			lx = neighbour->size.x - 1;
			break;
		case DirPy:
			ly = 0;
			break;
		case DirNy:
			ly = neighbour->size.y - 1;
			break;
		case DirPz:
			lz = 0;
			break;
		case DirNz:
			lz = neighbour->size.z - 1;
			break;
		default:
			break;
		}
		if (!neighbour->in_bounds(lx, ly, lz))
		{
			return nullptr;
		}
		const int index = neighbour->index(lx, ly, lz);
		const int32_t id = neighbour->ids[static_cast<std::size_t>(index)];
		if (id == 0)
		{
			return nullptr;
		}
		const std::uint8_t orientation = neighbour->orientations.size() == neighbour->ids.size()
											 ? static_cast<std::uint8_t>(neighbour->orientations[static_cast<std::size_t>(index)] & 7u)
											 : 0u;
		const ShapeDefinition *shape = _spec->find_shape(id);
		if (shape == nullptr)
		{
			shape = &_spec->fallback_shape();
		}
		const CellTemplate &entry = _get_template(*shape, orientation, stats);
		return entry.has_geometry ? &entry : nullptr;
	}

	bool Mesher::_fully_occludes(CellTemplate &blocker, int direction)
	{
		std::int8_t &cached = blocker.fully_occludes[static_cast<std::size_t>(direction)];
		if (cached >= 0)
		{
			return cached != 0;
		}
		bool result = false;
		if (blocker.has_outer[static_cast<std::size_t>(opposite_dir(direction))])
		{
			if (blocker.full_face[static_cast<std::size_t>(opposite_dir(direction))])
			{
				result = true;
			}
			else
			{
				result = blocker_fully_occludes(*blocker.shape, direction, _tolerance);
			}
		}
		cached = result ? 1 : 0;
		return result;
	}

	const OcclusionResult &Mesher::_occlusion(
		const CellTemplate &source,
		const CellTemplate &blocker,
		int direction,
		MeshStats *stats)
	{
		const std::uint64_t key = occlusion_cache_key(
			source.shape_index,
			source.orientation,
			blocker.shape_index,
			blocker.orientation,
			direction);
		const auto local = _local_occlusion.find(key);
		if (local != _local_occlusion.end())
		{
			if (stats != nullptr)
			{
				stats->occlusion_local_hits += 1;
			}
			return *local->second;
		}
		std::shared_ptr<const OcclusionResult> result = _cache->get(
			source.shape_index,
			source.orientation,
			*source.shape,
			blocker.shape_index,
			blocker.orientation,
			*blocker.shape,
			direction,
			_tolerance);
		if (_local_occlusion.size() < kLocalOcclusionLimit)
		{
			_local_occlusion.emplace(key, result);
		}
		return *result;
	}

	void Mesher::_ensure_isolated(CellTemplate &entry)
	{
		if (entry.isolated_built)
		{
			return;
		}
		std::size_t vertex_count = entry.inner.size();
		for (const auto &face : entry.outer)
		{
			vertex_count += face.size();
		}
		entry.isolated.reserve(vertex_count);
		for (const auto &face : entry.outer)
		{
			entry.isolated.insert(entry.isolated.end(), face.begin(), face.end());
		}
		entry.isolated.insert(entry.isolated.end(), entry.inner.begin(), entry.inner.end());
		entry.isolated_built = true;
	}

	MeshArrays Mesher::build(const Volume &volume, const NeighbourVolumes &neighbours, bool cutaway, MeshStats *stats)
	{
		MeshStats local_stats;
		MeshStats *st = stats != nullptr ? stats : &local_stats;
		*st = MeshStats{};
		MeshArrays arrays;
		if (!_spec)
		{
			return arrays;
		}
		const int dx = volume.size.x;
		const int dy = volume.size.y;
		const int dz = volume.size.z;
		if (dx <= 0 || dy <= 0 || dz <= 0)
		{
			return arrays;
		}
		const std::size_t cell_count = static_cast<std::size_t>(dx) * static_cast<std::size_t>(dy) * static_cast<std::size_t>(dz);
		if (volume.ids.size() < cell_count)
		{
			return arrays;
		}
		const int y_limit = cutaway ? std::max(0, dy - 1) : dy;
		const std::size_t stride_x = 1;
		const std::size_t stride_y = static_cast<std::size_t>(dx);
		const std::size_t stride_z = static_cast<std::size_t>(dx) * static_cast<std::size_t>(dy);
		const bool has_orientations = volume.orientations.size() == volume.ids.size();
		st->cells = static_cast<std::uint64_t>(static_cast<std::size_t>(dx) * static_cast<std::size_t>(y_limit) * static_cast<std::size_t>(dz));

		_cell_templates.assign(cell_count, nullptr);
		std::vector<CellTemplate *> &cell_templates = _cell_templates;
		for (int z = 0; z < dz; ++z)
		{
			for (int y = 0; y < y_limit; ++y)
			{
				const std::size_t row = static_cast<std::size_t>(y) * stride_y + static_cast<std::size_t>(z) * stride_z;
				for (int x = 0; x < dx; ++x)
				{
					const std::size_t index = row + static_cast<std::size_t>(x);
					const int32_t id = volume.ids[index];
					if (id == 0)
					{
						continue;
					}
					const ShapeDefinition *shape = _spec->find_shape(id);
					if (shape == nullptr)
					{
						shape = &_spec->fallback_shape();
					}
					const std::uint8_t orientation = has_orientations
														 ? static_cast<std::uint8_t>(volume.orientations[index] & 7u)
														 : 0u;
					CellTemplate &entry = _get_template(*shape, orientation, st);
					if (!entry.has_geometry)
					{
						continue;
					}
					cell_templates[index] = &entry;
					st->occupied_cells += 1;
				}
			}
		}

		for (int z = 0; z < dz; ++z)
		{
			for (int y = 0; y < y_limit; ++y)
			{
				const std::size_t row = static_cast<std::size_t>(y) * stride_y + static_cast<std::size_t>(z) * stride_z;
				for (int x = 0; x < dx; ++x)
				{
					const std::size_t index = row + static_cast<std::size_t>(x);
					CellTemplate *entry = cell_templates[index];
					if (entry == nullptr)
					{
						continue;
					}
					CellTemplate &cell = *entry;
					SurfaceArrays &target_surface = arrays.surface(cell.render_group, cell.alpha_blend);
					std::vector<MeshVertex> &out_vertices = target_surface.vertices;
					const Vector3 origin(static_cast<float>(x), static_cast<float>(y), static_cast<float>(z));
					// Isolated interior cells cannot be clipped by a neighbour and cannot
					// have a closed inner shell: copy their full prebuilt surface at once.
					if (x > 0 && x + 1 < dx && y > 0 && y + 1 < dy && z > 0 && z + 1 < dz &&
						cell_templates[index - stride_x] == nullptr &&
						cell_templates[index + stride_x] == nullptr &&
						cell_templates[index - stride_y] == nullptr &&
						cell_templates[index + stride_y] == nullptr &&
						cell_templates[index - stride_z] == nullptr &&
						cell_templates[index + stride_z] == nullptr)
					{
						_ensure_isolated(cell);
						append_translated(out_vertices, cell.isolated, origin);
						st->isolated_cells += 1;
						continue;
					}

					bool closed = cell.has_inner;
					for (int direction = 0; direction < kDirectionCount; ++direction)
					{
						const std::size_t d = static_cast<std::size_t>(direction);
						const std::vector<MeshVertex> &face = cell.outer[d];
						const bool has_face = !face.empty();
						if (!closed && !has_face)
						{
							continue;
						}
						const DirectionInfo &info = direction_info(direction);
						const int nx = x + info.dx;
						const int ny = y + info.dy;
						const int nz = z + info.dz;
						CellTemplate *blocker = nullptr;
						if (nx >= 0 && nx < dx && ny >= 0 && ny < dy && nz >= 0 && nz < dz)
						{
							blocker = cell_templates[static_cast<std::size_t>(nx) + static_cast<std::size_t>(ny) * stride_y + static_cast<std::size_t>(nz) * stride_z];
						}
						else
						{
							blocker = const_cast<CellTemplate *>(_neighbour_template(neighbours, x, y, z, direction, st));
						}
						// Alpha-blend neighbours do not hide opaque faces behind them; alpha-blend
						// faces themselves are still occluded/clipped normally.
						if (blocker != nullptr && !cell.alpha_blend && blocker->alpha_blend)
						{
							blocker = nullptr;
						}
						if (blocker != nullptr)
						{
							const std::size_t opposite = static_cast<std::size_t>(opposite_dir(direction));
							const bool can_occlude = blocker->has_outer[opposite];
							bool fully_occludes = false;
							if (can_occlude)
							{
								fully_occludes = _fully_occludes(*blocker, direction);
							}
							if (closed && !fully_occludes)
							{
								closed = false;
							}
							if (has_face)
							{
								if (fully_occludes)
								{
									st->outer_faces_fully_occluded += 1;
								}
								else if (!can_occlude)
								{
									append_translated(out_vertices, face, origin);
									st->outer_faces_emitted += 1;
								}
								else
								{
									const OcclusionResult &visible = _occlusion(cell, *blocker, direction, st);
									append_occlusion(out_vertices, visible, origin);
									st->outer_faces_clipped += 1;
								}
							}
						}
						else
						{
							if (closed)
							{
								closed = false;
							}
							if (has_face)
							{
								append_translated(out_vertices, face, origin);
								st->outer_faces_emitted += 1;
							}
						}
					}
					if (cell.has_inner)
					{
						if (closed)
						{
							st->inner_skipped_closed += 1;
						}
						else
						{
							append_translated(out_vertices, cell.inner, origin);
							st->inner_emitted += 1;
						}
					}
				}
			}
		}
		arrays.sort_surfaces();
		// Drop empty groups so consumers only see non-empty surfaces.
		std::erase_if(arrays.surfaces, [](const SurfaceArrays &surface_entry) {
			return surface_entry.vertices.empty();
		});
		st->surfaces = static_cast<std::uint64_t>(arrays.surfaces.size());
		st->triangles = static_cast<std::uint64_t>(arrays.total_triangle_count());
		st->alpha_blend_triangles = static_cast<std::uint64_t>(arrays.alpha_blend_triangle_count());
		return arrays;
	}

	MeshArrays build_volume_mesh(const Volume &volume, const MeshSpec &spec, bool cutaway)
	{
		MeshSpecPtr shared = std::make_shared<MeshSpec>(spec);
		Mesher mesher(std::move(shared));
		return mesher.build(volume, {}, cutaway);
	}
}
