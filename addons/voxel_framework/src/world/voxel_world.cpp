#include "voxel_world.hpp"

#include <algorithm>
#include <bit>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <limits>
#include <utility>

#include <godot_cpp/classes/box_shape3d.hpp>
#include <godot_cpp/classes/concave_polygon_shape3d.hpp>
#include <godot_cpp/core/class_db.hpp>

namespace vx
{
	namespace
	{
		[[nodiscard]] double now_ms() noexcept
		{
			return std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now().time_since_epoch()).count();
		}

		[[nodiscard]] int floor_div(int value, int divisor) noexcept
		{
			int quotient = value / divisor;
			const int remainder = value % divisor;
			if (remainder != 0 && ((remainder < 0) != (divisor < 0)))
			{
				--quotient;
			}
			return quotient;
		}

		[[nodiscard]] godot::Vector3 floor_vec(const godot::Vector3 &v) noexcept
		{
			return {std::floor(v.x), std::floor(v.y), std::floor(v.z)};
		}
	}

	VoxelWorld::VoxelWorld() = default;

	void VoxelWorld::_bind_methods()
	{
		godot::ClassDB::bind_method(godot::D_METHOD("set_registry", "registry"), &VoxelWorld::set_registry);
		godot::ClassDB::bind_method(godot::D_METHOD("get_registry"), &VoxelWorld::get_registry);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::OBJECT, "registry", godot::PROPERTY_HINT_RESOURCE_TYPE, "VoxelRegistry"), "set_registry", "get_registry");

		godot::ClassDB::bind_method(godot::D_METHOD("set_seed", "seed"), &VoxelWorld::set_seed);
		godot::ClassDB::bind_method(godot::D_METHOD("get_seed"), &VoxelWorld::get_seed);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::INT, "seed"), "set_seed", "get_seed");

		godot::ClassDB::bind_method(godot::D_METHOD("set_voxel_size", "size"), &VoxelWorld::set_voxel_size);
		godot::ClassDB::bind_method(godot::D_METHOD("get_voxel_size"), &VoxelWorld::get_voxel_size);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::FLOAT, "voxel_size"), "set_voxel_size", "get_voxel_size");

		godot::ClassDB::bind_method(godot::D_METHOD("set_chunk_size", "size"), &VoxelWorld::set_chunk_size);
		godot::ClassDB::bind_method(godot::D_METHOD("get_chunk_size"), &VoxelWorld::get_chunk_size);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::INT, "chunk_size"), "set_chunk_size", "get_chunk_size");

		godot::ClassDB::bind_method(godot::D_METHOD("set_view_distance", "distance"), &VoxelWorld::set_view_distance);
		godot::ClassDB::bind_method(godot::D_METHOD("get_view_distance"), &VoxelWorld::get_view_distance);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::INT, "view_distance"), "set_view_distance", "get_view_distance");

		godot::ClassDB::bind_method(godot::D_METHOD("set_vertical_radius", "radius"), &VoxelWorld::set_vertical_radius);
		godot::ClassDB::bind_method(godot::D_METHOD("get_vertical_radius"), &VoxelWorld::get_vertical_radius);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::INT, "vertical_radius"), "set_vertical_radius", "get_vertical_radius");

		godot::ClassDB::bind_method(godot::D_METHOD("set_stream_priority", "priority"), &VoxelWorld::set_stream_priority);
		godot::ClassDB::bind_method(godot::D_METHOD("get_stream_priority"), &VoxelWorld::get_stream_priority);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::INT, "stream_priority"), "set_stream_priority", "get_stream_priority");

		godot::ClassDB::bind_method(godot::D_METHOD("set_worker_threads", "threads"), &VoxelWorld::set_worker_threads);
		godot::ClassDB::bind_method(godot::D_METHOD("get_worker_threads"), &VoxelWorld::get_worker_threads);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::INT, "worker_threads"), "set_worker_threads", "get_worker_threads");

		godot::ClassDB::bind_method(godot::D_METHOD("set_stream_center", "center"), &VoxelWorld::set_stream_center);
		godot::ClassDB::bind_method(godot::D_METHOD("get_stream_center"), &VoxelWorld::get_stream_center);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::VECTOR3, "stream_center"), "set_stream_center", "get_stream_center");

		godot::ClassDB::bind_method(godot::D_METHOD("set_stream_target", "path"), &VoxelWorld::set_stream_target);
		godot::ClassDB::bind_method(godot::D_METHOD("get_stream_target"), &VoxelWorld::get_stream_target);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::NODE_PATH, "stream_target"), "set_stream_target", "get_stream_target");

		godot::ClassDB::bind_method(godot::D_METHOD("set_collision_enabled", "enabled"), &VoxelWorld::set_collision_enabled);
		godot::ClassDB::bind_method(godot::D_METHOD("get_collision_enabled"), &VoxelWorld::get_collision_enabled);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::BOOL, "collision_enabled"), "set_collision_enabled", "get_collision_enabled");
		godot::ClassDB::bind_method(godot::D_METHOD("set_local_observer_enabled", "enabled"), &VoxelWorld::set_local_observer_enabled);
		godot::ClassDB::bind_method(godot::D_METHOD("get_local_observer_enabled"), &VoxelWorld::get_local_observer_enabled);
		ADD_PROPERTY(godot::PropertyInfo(godot::Variant::BOOL, "local_observer_enabled"), "set_local_observer_enabled", "get_local_observer_enabled");

		godot::ClassDB::bind_method(godot::D_METHOD("set_stream_observer", "id", "position", "view_distance", "vertical_radius", "priority"), &VoxelWorld::set_stream_observer, DEFVAL(-1), DEFVAL(-1), DEFVAL(0));
		godot::ClassDB::bind_method(godot::D_METHOD("set_stream_observer_target", "id", "target", "view_distance", "vertical_radius", "priority"), &VoxelWorld::set_stream_observer_target, DEFVAL(-1), DEFVAL(-1), DEFVAL(0));
		godot::ClassDB::bind_method(godot::D_METHOD("remove_stream_observer", "id"), &VoxelWorld::remove_stream_observer);
		godot::ClassDB::bind_method(godot::D_METHOD("clear_stream_observers"), &VoxelWorld::clear_stream_observers);
		godot::ClassDB::bind_method(godot::D_METHOD("get_stream_observers"), &VoxelWorld::get_stream_observers);
		godot::ClassDB::bind_method(godot::D_METHOD("get_observer_chunks", "id"), &VoxelWorld::get_observer_chunks);
		godot::ClassDB::bind_method(godot::D_METHOD("get_wanted_chunks"), &VoxelWorld::get_wanted_chunks);
		godot::ClassDB::bind_method(godot::D_METHOD("get_loaded_chunks"), &VoxelWorld::get_loaded_chunks);

		godot::ClassDB::bind_method(godot::D_METHOD("supply_chunk_volume", "chunk_coord", "ids", "orientations"), &VoxelWorld::supply_chunk_volume, DEFVAL(godot::PackedByteArray()));
		godot::ClassDB::bind_method(godot::D_METHOD("export_chunk_volume", "chunk_coord"), &VoxelWorld::export_chunk_volume);

		godot::ClassDB::bind_method(godot::D_METHOD("reload_content"), &VoxelWorld::reload_content);
		godot::ClassDB::bind_method(godot::D_METHOD("get_stats"), &VoxelWorld::get_stats);
		godot::ClassDB::bind_method(godot::D_METHOD("get_chunk_info", "chunk_coord"), &VoxelWorld::get_chunk_info);
		godot::ClassDB::bind_method(godot::D_METHOD("raycast_voxel", "from", "direction", "max_distance", "filter"), &VoxelWorld::raycast_voxel, DEFVAL(godot::Callable()));
		godot::ClassDB::bind_method(godot::D_METHOD("get_voxel_tags", "global_cell"), &VoxelWorld::get_voxel_tags);
		godot::ClassDB::bind_method(godot::D_METHOD("has_voxel_tag", "global_cell", "tag"), &VoxelWorld::has_voxel_tag);
		godot::ClassDB::bind_method(godot::D_METHOD("set_voxel", "global_cell", "id"), &VoxelWorld::set_voxel);
		godot::ClassDB::bind_method(godot::D_METHOD("set_voxel_oriented", "global_cell", "id", "horizontal_turns", "vertical_flip"), &VoxelWorld::set_voxel_oriented, DEFVAL(0), DEFVAL(false));
		godot::ClassDB::bind_method(godot::D_METHOD("apply_voxel_edits", "edits"), &VoxelWorld::apply_voxel_edits);
		godot::ClassDB::bind_method(godot::D_METHOD("is_chunk_loaded", "chunk_coord"), &VoxelWorld::is_chunk_loaded);
		godot::ClassDB::bind_method(godot::D_METHOD("get_voxel", "global_cell"), &VoxelWorld::get_voxel);
		godot::ClassDB::bind_method(godot::D_METHOD("get_voxel_orientation", "global_cell"), &VoxelWorld::get_voxel_orientation);

		ADD_SIGNAL(godot::MethodInfo("chunk_loaded", godot::PropertyInfo(godot::Variant::VECTOR3I, "chunk_coord")));
		ADD_SIGNAL(godot::MethodInfo("chunk_unloaded", godot::PropertyInfo(godot::Variant::VECTOR3I, "chunk_coord")));
		ADD_SIGNAL(godot::MethodInfo("chunk_requested", godot::PropertyInfo(godot::Variant::VECTOR3I, "chunk_coord")));
		ADD_SIGNAL(godot::MethodInfo("chunk_remeshed", godot::PropertyInfo(godot::Variant::VECTOR3I, "chunk_coord")));
		ADD_SIGNAL(godot::MethodInfo("voxel_changed", godot::PropertyInfo(godot::Variant::VECTOR3I, "cell"), godot::PropertyInfo(godot::Variant::INT, "id")));
		ADD_SIGNAL(godot::MethodInfo("voxels_changed", godot::PropertyInfo(godot::Variant::INT, "count")));
		ADD_SIGNAL(godot::MethodInfo("edits_applied", godot::PropertyInfo(godot::Variant::ARRAY, "edits")));
	}

	VoxelWorld::~VoxelWorld()
	{
		_stop_workers();
	}

	void VoxelWorld::_ready()
	{
		_needs_restart = true;
	}

	void VoxelWorld::_exit_tree()
	{
		_stop_workers();
		for (auto &[coord, chunk] : _chunks)
		{
			(void)coord;
			_free_chunk_nodes(chunk);
		}
		_chunks.clear();
	}

	// ==================================================================
	// Configuration
	// ==================================================================

	void VoxelWorld::set_registry(const godot::Ref<VoxelRegistry> &registry)
	{
		_registry = registry;
		_needs_restart = true;
	}

	godot::Ref<VoxelRegistry> VoxelWorld::get_registry() const
	{
		return _registry;
	}

	void VoxelWorld::set_seed(int seed)
	{
		if (_seed != seed)
		{
			_seed = seed;
			_needs_restart = true;
		}
	}

	int VoxelWorld::get_seed() const
	{
		return _seed;
	}

	void VoxelWorld::set_voxel_size(float size)
	{
		_voxel_size = std::max(0.05f, size);
		_stream_dirty = true;
	}

	float VoxelWorld::get_voxel_size() const
	{
		return _voxel_size;
	}

	void VoxelWorld::set_chunk_size(int size)
	{
		const int clamped = std::clamp(size, 8, 32);
		if (_chunk_size != clamped)
		{
			_chunk_size = clamped;
			_needs_restart = true;
		}
	}

	int VoxelWorld::get_chunk_size() const
	{
		return _chunk_size;
	}

	void VoxelWorld::set_view_distance(int distance)
	{
		const int clamped = std::clamp(distance, 0, 8);
		if (_view_distance != clamped)
		{
			_view_distance = clamped;
			_stream_dirty = true;
		}
	}

	int VoxelWorld::get_view_distance() const
	{
		return _view_distance;
	}

	void VoxelWorld::set_vertical_radius(int radius)
	{
		const int clamped = std::clamp(radius, 0, 4);
		if (_vertical_radius != clamped)
		{
			_vertical_radius = clamped;
			_stream_dirty = true;
		}
	}

	int VoxelWorld::get_vertical_radius() const
	{
		return _vertical_radius;
	}

	void VoxelWorld::set_stream_priority(int priority)
	{
		const int clamped = std::clamp(priority, -1000, 1000);
		if (_stream_priority != clamped)
		{
			_stream_priority = clamped;
			_stream_dirty = true;
		}
	}

	int VoxelWorld::get_stream_priority() const
	{
		return _stream_priority;
	}

	void VoxelWorld::set_worker_threads(int threads)
	{
		const int clamped = std::clamp(threads, 1, 4);
		if (_worker_threads != clamped)
		{
			_worker_threads = clamped;
			_needs_restart = true;
		}
	}

	int VoxelWorld::get_worker_threads() const
	{
		return _worker_threads;
	}

	void VoxelWorld::set_stream_center(const godot::Vector3 &center)
	{
		_stream_center = center;
	}

	godot::Vector3 VoxelWorld::get_stream_center() const
	{
		return _stream_center;
	}

	void VoxelWorld::set_stream_target(const godot::NodePath &path)
	{
		_stream_target = path;
	}

	godot::NodePath VoxelWorld::get_stream_target() const
	{
		return _stream_target;
	}

	void VoxelWorld::set_collision_enabled(bool enabled)
	{
		if (_collision_enabled == enabled)
		{
			return;
		}
		_collision_enabled = enabled;
		for (auto &[coord, chunk] : _chunks)
		{
			if (!enabled)
			{
				_free_collision(chunk);
				continue;
			}
			if (chunk.volume)
			{
				_apply_collision(chunk, coord, *chunk.volume);
			}
		}
	}

	bool VoxelWorld::get_collision_enabled() const
	{
		return _collision_enabled;
	}

	void VoxelWorld::set_local_observer_enabled(bool enabled)
	{
		if (_local_observer_enabled == enabled)
		{
			return;
		}
		_local_observer_enabled = enabled;
		_stream_dirty = true;
	}

	bool VoxelWorld::get_local_observer_enabled() const
	{
		return _local_observer_enabled;
	}

	void VoxelWorld::reload_content()
	{
		_needs_restart = true;
	}

	// ==================================================================
	// Multi-observer streaming API
	// ==================================================================

	bool VoxelWorld::set_stream_observer(std::int64_t id, const godot::Vector3 &position, int view_distance, int vertical_radius, int priority)
	{
		if (id <= 0)
		{
			return false;
		}
		const int resolved_view = view_distance < 0 ? -1 : std::clamp(view_distance, 0, 8);
		const int resolved_vertical = vertical_radius < 0 ? -1 : std::clamp(vertical_radius, 0, 4);
		const int resolved_priority = std::clamp(priority, -1000, 1000);
		auto it = _observers.find(id);
		if (it == _observers.end())
		{
			StreamObserver observer;
			observer.id = id;
			observer.position = position;
			observer.view_distance = resolved_view;
			observer.vertical_radius = resolved_vertical;
			observer.priority = resolved_priority;
			_observers.emplace(id, observer);
			_stream_dirty = true;
			return true;
		}
		StreamObserver &observer = it->second;
		// Position/target updates are picked up by the per-frame chunk-center comparison;
		// only structural changes force a full streaming recompute (cheap per-frame updates
		// for many networked players).
		const bool structural = observer.view_distance != resolved_view ||
								observer.vertical_radius != resolved_vertical ||
								observer.priority != resolved_priority ||
								!observer.target.is_empty();
		observer.position = position;
		observer.target = godot::NodePath();
		observer.view_distance = resolved_view;
		observer.vertical_radius = resolved_vertical;
		observer.priority = resolved_priority;
		if (structural)
		{
			_stream_dirty = true;
		}
		return true;
	}

	bool VoxelWorld::set_stream_observer_target(std::int64_t id, const godot::NodePath &target, int view_distance, int vertical_radius, int priority)
	{
		if (id <= 0)
		{
			return false;
		}
		const int resolved_view = view_distance < 0 ? -1 : std::clamp(view_distance, 0, 8);
		const int resolved_vertical = vertical_radius < 0 ? -1 : std::clamp(vertical_radius, 0, 4);
		const int resolved_priority = std::clamp(priority, -1000, 1000);
		auto it = _observers.find(id);
		if (it == _observers.end())
		{
			StreamObserver observer;
			observer.id = id;
			observer.target = target;
			observer.view_distance = resolved_view;
			observer.vertical_radius = resolved_vertical;
			observer.priority = resolved_priority;
			_observers.emplace(id, observer);
			_stream_dirty = true;
			return true;
		}
		StreamObserver &observer = it->second;
		const bool structural = observer.view_distance != resolved_view ||
								observer.vertical_radius != resolved_vertical ||
								observer.priority != resolved_priority;
		observer.target = target;
		observer.view_distance = resolved_view;
		observer.vertical_radius = resolved_vertical;
		observer.priority = resolved_priority;
		if (structural)
		{
			_stream_dirty = true;
		}
		return true;
	}

	bool VoxelWorld::remove_stream_observer(std::int64_t id)
	{
		const bool removed = _observers.erase(id) > 0;
		if (removed)
		{
			_stream_dirty = true;
		}
		return removed;
	}

	void VoxelWorld::clear_stream_observers()
	{
		if (!_observers.empty())
		{
			_observers.clear();
			_stream_dirty = true;
		}
	}

	godot::Array VoxelWorld::get_stream_observers() const
	{
		godot::Array result;
		const auto append_observer = [&](std::int64_t id, const godot::Vector3 &position, const godot::NodePath &target, int view_distance, int vertical_radius, int priority) {
			const ChunkCoord center = _chunk_coord_at(position);
			godot::Dictionary entry;
			entry["id"] = id;
			entry["position"] = position;
			entry["target"] = target;
			entry["center"] = godot::Vector3i(center.x, center.y, center.z);
			entry["view_distance"] = view_distance;
			entry["vertical_radius"] = vertical_radius;
			entry["priority"] = priority;
			const auto chunks = _observer_chunks.find(id);
			entry["wanted_chunks"] = chunks == _observer_chunks.end() ? 0 : static_cast<int>(chunks->second.size());
			result.push_back(entry);
		};
		if (_local_observer_enabled)
		{
			append_observer(0, _target_position(), _stream_target, _view_distance, _vertical_radius, _stream_priority);
		}
		for (const auto &[id, observer] : _observers)
		{
			const int view_distance = observer.view_distance < 0 ? _view_distance : observer.view_distance;
			const int vertical_radius = observer.vertical_radius < 0 ? _vertical_radius : observer.vertical_radius;
			append_observer(id, _observer_position(observer), observer.target, view_distance, vertical_radius, observer.priority);
		}
		return result;
	}

	godot::Array VoxelWorld::get_observer_chunks(std::int64_t id) const
	{
		godot::Array result;
		const auto it = _observer_chunks.find(id);
		if (it == _observer_chunks.end())
		{
			return result;
		}
		for (const ChunkCoord &coord : it->second)
		{
			result.push_back(godot::Vector3i(coord.x, coord.y, coord.z));
		}
		return result;
	}

	godot::Array VoxelWorld::get_wanted_chunks() const
	{
		godot::Array result;
		for (const auto &[coord, cost] : _wanted_costs)
		{
			(void)cost;
			result.push_back(godot::Vector3i(coord.x, coord.y, coord.z));
		}
		return result;
	}

	godot::Array VoxelWorld::get_loaded_chunks() const
	{
		godot::Array result;
		for (const auto &[coord, chunk] : _chunks)
		{
			(void)chunk;
			result.push_back(godot::Vector3i(coord.x, coord.y, coord.z));
		}
		return result;
	}

	godot::Dictionary VoxelWorld::export_chunk_volume(const godot::Vector3i &coord) const
	{
		godot::Dictionary result;
		result["loaded"] = false;
		const auto it = _chunks.find({coord.x, coord.y, coord.z});
		if (it == _chunks.end())
		{
			return result;
		}
		const Volume &volume = *it->second.volume;
		const int64_t count = static_cast<int64_t>(volume.ids.size());
		godot::PackedInt32Array ids;
		ids.resize(count);
		int32_t *ids_ptr = ids.ptrw();
		for (int64_t i = 0; i < count; ++i)
		{
			ids_ptr[i] = volume.ids[static_cast<std::size_t>(i)];
		}
		godot::PackedByteArray orientations;
		orientations.resize(count);
		uint8_t *orientations_ptr = orientations.ptrw();
		const bool has_orientations = volume.orientations.size() == volume.ids.size();
		for (int64_t i = 0; i < count; ++i)
		{
			orientations_ptr[i] = has_orientations ? static_cast<std::uint8_t>(volume.orientations[static_cast<std::size_t>(i)] & 7u) : 0u;
		}
		result["loaded"] = true;
		result["size"] = volume.size;
		result["ids"] = ids;
		result["orientations"] = orientations;
		result["hash"] = godot::String(hex_hash(volume_hash(volume)).c_str());
		return result;
	}

	bool VoxelWorld::supply_chunk_volume(const godot::Vector3i &chunk_coord, const godot::PackedInt32Array &ids, const godot::PackedByteArray &orientations)
	{
		const ChunkCoord coord{chunk_coord.x, chunk_coord.y, chunk_coord.z};
		if (_chunks.find(coord) != _chunks.end())
		{
			return false;
		}
		if (_wanted_costs.find(coord) == _wanted_costs.end() || !_main_mesher || !_worker_spec)
		{
			return false;
		}
		const int64_t count = static_cast<int64_t>(_chunk_size) * _chunk_size * _chunk_size;
		if (ids.size() != count)
		{
			return false;
		}
		if (!orientations.is_empty() && orientations.size() != count)
		{
			return false;
		}
		auto volume = std::make_shared<Volume>();
		volume->allocate(godot::Vector3i(_chunk_size, _chunk_size, _chunk_size));
		const int32_t *source_ids = ids.ptr();
		const bool has_source_orientations = !orientations.is_empty();
		const uint8_t *source_orientations = has_source_orientations ? orientations.ptr() : nullptr;
		for (int64_t i = 0; i < count; ++i)
		{
			volume->ids[static_cast<std::size_t>(i)] = source_ids[i];
			if (has_source_orientations)
			{
				volume->orientations[static_cast<std::size_t>(i)] = static_cast<std::uint8_t>(source_orientations[i] & 7u);
			}
		}
		std::array<VolumePtr, kDirectionCount> neighbour_volumes;
		std::array<std::uint64_t, kDirectionCount> seen_versions{};
		{
			const std::lock_guard<std::mutex> lock(_mutex);
			_capture_neighbours_locked(coord, neighbour_volumes, seen_versions);
		}
		_requested.erase(coord);
		if (_worker_threads > 1 && !_workers.empty())
		{
			// With a worker pool the freshly supplied volume is published immediately
			// (so neighbours/edits/streaming see it) while occlusion meshing and greedy
			// collision generation run on a worker instead of blocking the main thread.
			_install_chunk_async(coord, std::move(volume), seen_versions);
			return true;
		}
		NeighbourVolumes neighbours;
		neighbours.volumes = neighbour_volumes;
		MeshStats stats;
		const double start = now_ms();
		const MeshArrays arrays = _main_mesher->build(*volume, neighbours, false, &stats);
		const double mesh_ms = now_ms() - start;
		_record_mesh_stats(stats, mesh_ms);
		_install_chunk(coord, std::move(volume), arrays, stats, seen_versions);
		return true;
	}

	// ==================================================================
	// Workers
	// ==================================================================

	void VoxelWorld::_stop_workers()
	{
		{
			const std::lock_guard<std::mutex> lock(_mutex);
			_stop = true;
			_jobs.clear();
			_completed.clear();
			_pending_remesh = 0;
			_snapshots.clear();
		}
		_cv.notify_all();
		for (std::thread &worker : _workers)
		{
			if (worker.joinable())
			{
				worker.join();
			}
		}
		_workers.clear();
	}

	void VoxelWorld::_start_workers()
	{
		_refresh_configuration();
	}

	void VoxelWorld::_refresh_configuration()
	{
		_stop_workers();
		for (auto &[coord, chunk] : _chunks)
		{
			(void)coord;
			_free_chunk_nodes(chunk);
		}
		_chunks.clear();
		_loaded_triangles = 0;
		_next_version = 0;
		_wanted_costs.clear();
		_requested.clear();
		_observer_state.clear();
		_observer_chunks.clear();
		_stream_dirty = true;
		_last_mesh_stats = MeshStats{};
		_total_mesh_stats = MeshStats{};
		_group_materials.clear();
		_box_shape_cache.clear();
		_fallback_material = default_shape_material();
		_collision_spec = std::make_shared<CollisionSpec>();
		if (_registry.is_valid())
		{
			MeshSpec spec = _registry->make_mesh_spec();
			_worker_spec = std::make_shared<MeshSpec>(std::move(spec));
			_group_materials.reserve(static_cast<std::size_t>(_worker_spec->render_group_count));
			for (std::int32_t group = 0; group < _worker_spec->render_group_count; ++group)
			{
				_group_materials.push_back(_registry->make_material_for_group(group));
			}
			_fallback_material = _registry->make_fallback_material();
			_collision_spec = std::make_shared<CollisionSpec>(_registry->make_collision_spec());
		}
		else
		{
			_worker_spec = std::make_shared<MeshSpec>(make_default_mesh_spec());
		}
		_collision_builds = 0;
		_collision_cache_hits = 0;
		_collision_build_ms = 0.0;
		_loaded_collision_boxes = 0;
		_loaded_collision_shapes = 0;
		_loaded_collision_triangles = 0;
		_worker_cache = std::make_shared<OcclusionCache>();
		_main_mesher = std::make_unique<Mesher>(_worker_spec, _worker_cache);
		{
			const std::lock_guard<std::mutex> lock(_mutex);
			_stop = false;
			_jobs.clear();
			_completed.clear();
			_snapshots.clear();
			_pending_remesh = 0;
		}
		const int count = std::clamp(_worker_threads, 1, 4);
		_workers.reserve(static_cast<std::size_t>(count));
		for (int i = 0; i < count; ++i)
		{
			_workers.emplace_back(&VoxelWorld::_worker_loop, this);
		}
		_needs_restart = false;
	}

	void VoxelWorld::_worker_loop()
	{
		const MeshSpecPtr spec = _worker_spec;
		const std::shared_ptr<OcclusionCache> cache = _worker_cache;
		Mesher mesher(spec, cache);
		for (;;)
		{
			MeshJob job;
			{
				std::unique_lock<std::mutex> lock(_mutex);
				_cv.wait(lock, [this]() { return _stop || !_jobs.empty(); });
				if (_stop)
				{
					return;
				}
				std::pop_heap(_jobs.begin(), _jobs.end(), &VoxelWorld::_job_lower_priority);
				job = std::move(_jobs.back());
				_jobs.pop_back();
			}
			const double start = now_ms();
			ChunkResult result;
			result.coord = job.coord;
			NeighbourVolumes neighbours;
			neighbours.volumes = job.neighbours;
			MeshStats stats;
			result.arrays = mesher.build(*job.target, neighbours, false, &stats);
			result.stats = stats;
			result.mesh_ms = now_ms() - start;
			if (job.build_collision && job.collision_spec)
			{
				const double collision_start = now_ms();
				result.collision = build_chunk_collision(*job.target, *job.collision_spec, job.voxel_size);
				result.collision_signature = collision_volume_signature(*job.target, *job.collision_spec, job.voxel_size);
				result.has_collision = true;
				result.collision_ms = now_ms() - collision_start;
			}
			result.version = job.version;
			{
				const std::lock_guard<std::mutex> lock(_mutex);
				if (_stop)
				{
					return;
				}
				_completed.push_back(std::move(result));
			}
		}
	}

	// ==================================================================
	// Streaming (multi-observer)
	// ==================================================================

	godot::Vector3 VoxelWorld::_target_position() const
	{
		if (!_stream_target.is_empty())
		{
			const godot::Node *node = get_node_or_null(_stream_target);
			if (node != nullptr)
			{
				const auto *node3d = godot::Object::cast_to<godot::Node3D>(node);
				if (node3d != nullptr)
				{
					return node3d->get_global_position();
				}
			}
		}
		return _stream_center;
	}

	godot::Vector3 VoxelWorld::_observer_position(const StreamObserver &observer) const
	{
		if (!observer.target.is_empty())
		{
			const godot::Node *node = get_node_or_null(observer.target);
			if (node != nullptr)
			{
				const auto *node3d = godot::Object::cast_to<godot::Node3D>(node);
				if (node3d != nullptr)
				{
					return node3d->get_global_position();
				}
			}
		}
		return observer.position;
	}

	std::vector<VoxelWorld::ObserverRuntime> VoxelWorld::_collect_observers() const
	{
		std::vector<ObserverRuntime> observers;
		observers.reserve(_observers.size() + 1);
		if (_local_observer_enabled)
		{
			ObserverRuntime local;
			local.id = 0;
			local.position = _target_position();
			local.center = _chunk_coord_at(local.position);
			local.view_distance = _view_distance;
			local.vertical_radius = _vertical_radius;
			local.priority = std::clamp(_stream_priority, -1000, 1000);
			observers.push_back(local);
		}
		for (const auto &[id, observer] : _observers)
		{
			ObserverRuntime runtime;
			runtime.id = id;
			runtime.position = _observer_position(observer);
			runtime.center = _chunk_coord_at(runtime.position);
			runtime.view_distance = std::clamp(observer.view_distance < 0 ? _view_distance : observer.view_distance, 0, 8);
			runtime.vertical_radius = std::clamp(observer.vertical_radius < 0 ? _vertical_radius : observer.vertical_radius, 0, 4);
			runtime.priority = std::clamp(observer.priority, -1000, 1000);
			observers.push_back(runtime);
		}
		return observers;
	}

	ChunkCoord VoxelWorld::_chunk_coord_at(const godot::Vector3 &position) const
	{
		const godot::Vector3 cell_f = floor_vec(position / _voxel_size);
		return {
			floor_div(static_cast<int>(cell_f.x), _chunk_size),
			floor_div(static_cast<int>(cell_f.y), _chunk_size),
			floor_div(static_cast<int>(cell_f.z), _chunk_size)};
	}

	ChunkCoord VoxelWorld::_chunk_coord_for_cell(const godot::Vector3i &cell) const
	{
		return {
			floor_div(cell.x, _chunk_size),
			floor_div(cell.y, _chunk_size),
			floor_div(cell.z, _chunk_size)};
	}

	ChunkCoord VoxelWorld::_key_for(int x, int y, int z) const
	{
		return {x, y, z};
	}

	ChunkCoord VoxelWorld::_offset_coord(const ChunkCoord &coord, int direction) noexcept
	{
		const DirectionInfo &info = direction_info(direction);
		return {coord.x + info.dx, coord.y + info.dy, coord.z + info.dz};
	}

	bool VoxelWorld::_job_lower_priority(const MeshJob &a, const MeshJob &b) noexcept
	{
		if (a.cost != b.cost)
		{
			return a.cost > b.cost;
		}
		return b.coord < a.coord;
	}

	void VoxelWorld::_recompute_streaming(const std::vector<ObserverRuntime> &observers)
	{
		_wanted_costs.clear();
		_observer_chunks.clear();
		for (const ObserverRuntime &observer : observers)
		{
			std::vector<ChunkCoord> &chunks = _observer_chunks[observer.id];
			const int horizontal = observer.view_distance;
			const int vertical = observer.vertical_radius;
			const std::int64_t factor = std::clamp<std::int64_t>(1000 - static_cast<std::int64_t>(observer.priority), 1, 2000);
			for (int dy = -vertical; dy <= vertical; ++dy)
			{
				const int world_y = observer.center.y + dy;
				for (int dz = -horizontal; dz <= horizontal; ++dz)
				{
					for (int dx = -horizontal; dx <= horizontal; ++dx)
					{
						if (dx * dx + dz * dz > horizontal * horizontal + horizontal)
						{
							continue;
						}
						const ChunkCoord coord{observer.center.x + dx, world_y, observer.center.z + dz};
						chunks.push_back(coord);
						const std::int64_t raw = static_cast<std::int64_t>(dx) * dx +
												 static_cast<std::int64_t>(dz) * dz +
												 2 * static_cast<std::int64_t>(dy) * dy;
						const std::int64_t cost = raw * factor;
						const auto existing = _wanted_costs.find(coord);
						if (existing == _wanted_costs.end())
						{
							_wanted_costs.emplace(coord, cost);
						}
						else if (cost < existing->second)
						{
							existing->second = cost;
						}
					}
				}
			}
		}

		const auto is_kept = [&observers](const ChunkCoord &coord) {
			for (const ObserverRuntime &observer : observers)
			{
				const int dx = coord.x - observer.center.x;
				const int dy = coord.y - observer.center.y;
				const int dz = coord.z - observer.center.z;
				const int keep_radius = observer.view_distance + 1;
				if (std::abs(dy) <= observer.vertical_radius + 1 && dx * dx + dz * dz <= keep_radius * (keep_radius + 1))
				{
					return true;
				}
			}
			return false;
		};

		// Determine chunks to unload and which kept neighbours lose an occluding border.
		std::vector<ChunkCoord> unloaded;
		std::set<ChunkCoord> remesh_after_unload;
		for (const auto &[coord, chunk] : _chunks)
		{
			if (is_kept(coord))
			{
				continue;
			}
			unloaded.push_back(coord);
			for (int direction = 0; direction < kDirectionCount; ++direction)
			{
				const ChunkCoord neighbour = _offset_coord(coord, direction);
				if (!is_kept(neighbour))
				{
					continue;
				}
				const auto it = _chunks.find(neighbour);
				if (it == _chunks.end())
				{
					continue;
				}
				if (chunk.boundary_solid[static_cast<std::size_t>(direction)] &&
					it->second.boundary_solid[static_cast<std::size_t>(opposite_dir(direction))])
				{
					remesh_after_unload.insert(neighbour);
				}
			}
		}
		for (const ChunkCoord &coord : unloaded)
		{
			const auto it = _chunks.find(coord);
			if (it == _chunks.end())
			{
				continue;
			}
			emit_signal("chunk_unloaded", godot::Vector3i(coord.x, coord.y, coord.z));
			_free_chunk_nodes(it->second);
			_remove_snapshot(coord);
			_chunks.erase(it);
		}
		for (const ChunkCoord &coord : remesh_after_unload)
		{
			if (_chunks.find(coord) != _chunks.end())
			{
				_queue_remesh(coord);
			}
		}

		for (auto it = _requested.begin(); it != _requested.end();)
		{
			if (_wanted_costs.find(*it) == _wanted_costs.end() || _chunks.find(*it) != _chunks.end())
			{
				it = _requested.erase(it);
			}
			else
			{
				++it;
			}
		}

		std::vector<ChunkCoord> new_requests;
		{
			const std::lock_guard<std::mutex> lock(_mutex);
			std::vector<MeshJob> kept;
			kept.reserve(_jobs.size());
			int dropped_remesh = 0;
			for (MeshJob &job : _jobs)
			{
				if (_chunks.find(job.coord) != _chunks.end())
				{
					kept.push_back(std::move(job));
				}
				else
				{
					dropped_remesh += 1;
				}
			}
			_pending_remesh = std::max(0, _pending_remesh - dropped_remesh);
			_jobs = std::move(kept);
			// The world never generates chunks: every wanted unloaded chunk is requested
			// from the external source (generator, network client, tools).
			for (const auto &[coord, cost] : _wanted_costs)
			{
				(void)cost;
				if (_chunks.find(coord) != _chunks.end())
				{
					continue;
				}
				if (_requested.find(coord) == _requested.end())
				{
					_requested.insert(coord);
					new_requests.push_back(coord);
				}
			}
			if (!_jobs.empty())
			{
				std::make_heap(_jobs.begin(), _jobs.end(), &VoxelWorld::_job_lower_priority);
			}
		}
		_cv.notify_all();
		for (const ChunkCoord &coord : new_requests)
		{
			if (_requested.find(coord) != _requested.end() && _chunks.find(coord) == _chunks.end())
			{
				emit_signal("chunk_requested", godot::Vector3i(coord.x, coord.y, coord.z));
			}
		}
	}

	void VoxelWorld::_update_streaming()
	{
		const std::vector<ObserverRuntime> observers = _collect_observers();
		bool changed = _stream_dirty || observers.size() != _observer_state.size();
		if (!changed)
		{
			for (const ObserverRuntime &runtime : observers)
			{
				const auto it = _observer_state.find(runtime.id);
				if (it == _observer_state.end())
				{
					changed = true;
					break;
				}
				const ObserverState state{runtime.center, runtime.view_distance, runtime.vertical_radius, runtime.priority};
				if (!(it->second == state))
				{
					changed = true;
					break;
				}
			}
		}
		if (!changed)
		{
			return;
		}
		_recompute_streaming(observers);
		_observer_state.clear();
		for (const ObserverRuntime &runtime : observers)
		{
			_observer_state[runtime.id] = {runtime.center, runtime.view_distance, runtime.vertical_radius, runtime.priority};
		}
		_stream_dirty = false;
	}

	// ==================================================================
	// Chunk lifecycle / meshing
	// ==================================================================

	void VoxelWorld::_publish_snapshot(const ChunkCoord &coord, const VolumePtr &volume, std::uint64_t volume_version)
	{
		const std::lock_guard<std::mutex> lock(_mutex);
		_snapshots[coord] = VolumeSnapshot{volume, volume_version};
	}

	void VoxelWorld::_remove_snapshot(const ChunkCoord &coord)
	{
		const std::lock_guard<std::mutex> lock(_mutex);
		_snapshots.erase(coord);
	}

	void VoxelWorld::_capture_neighbours_locked(
		const ChunkCoord &coord,
		std::array<VolumePtr, kDirectionCount> &out_volumes,
		std::array<std::uint64_t, kDirectionCount> &out_versions) const
	{
		for (int direction = 0; direction < kDirectionCount; ++direction)
		{
			const auto it = _snapshots.find(_offset_coord(coord, direction));
			if (it != _snapshots.end())
			{
				out_volumes[static_cast<std::size_t>(direction)] = it->second.volume;
				out_versions[static_cast<std::size_t>(direction)] = it->second.version;
			}
			else
			{
				out_volumes[static_cast<std::size_t>(direction)] = nullptr;
				out_versions[static_cast<std::size_t>(direction)] = 0;
			}
		}
	}

	void VoxelWorld::_capture_target_locked(
		const ChunkCoord &coord,
		VolumePtr &out_target,
		std::array<VolumePtr, kDirectionCount> &out_neighbours) const
	{
		const auto target = _snapshots.find(coord);
		out_target = target == _snapshots.end() ? nullptr : target->second.volume;
		for (int direction = 0; direction < kDirectionCount; ++direction)
		{
			const auto it = _snapshots.find(_offset_coord(coord, direction));
			out_neighbours[static_cast<std::size_t>(direction)] = it == _snapshots.end() ? nullptr : it->second.volume;
		}
	}

	void VoxelWorld::_record_mesh_stats(const MeshStats &stats, double mesh_ms)
	{
		_last_mesh_ms = mesh_ms;
		_last_mesh_stats = stats;
		_total_mesh_stats.cells += stats.cells;
		_total_mesh_stats.occupied_cells += stats.occupied_cells;
		_total_mesh_stats.outer_faces_emitted += stats.outer_faces_emitted;
		_total_mesh_stats.outer_faces_clipped += stats.outer_faces_clipped;
		_total_mesh_stats.outer_faces_fully_occluded += stats.outer_faces_fully_occluded;
		_total_mesh_stats.inner_emitted += stats.inner_emitted;
		_total_mesh_stats.inner_skipped_closed += stats.inner_skipped_closed;
		_total_mesh_stats.isolated_cells += stats.isolated_cells;
		_total_mesh_stats.occlusion_local_hits += stats.occlusion_local_hits;
		_total_mesh_stats.template_builds += stats.template_builds;
		_total_mesh_stats.triangles += stats.triangles;
		_total_mesh_stats.surfaces += stats.surfaces;
		_total_mesh_stats.alpha_blend_triangles += stats.alpha_blend_triangles;
	}

	void VoxelWorld::_free_chunk_nodes(LoadedChunk &chunk)
	{
		_loaded_triangles -= chunk.triangles;
		if (chunk.mesh != nullptr)
		{
			if (chunk.mesh->get_parent() == this)
			{
				remove_child(chunk.mesh);
			}
			chunk.mesh->queue_free();
			chunk.mesh = nullptr;
		}
		_free_collision(chunk);
		chunk.triangles = 0;
		chunk.alpha_blend_triangles = 0;
		chunk.vertices = 0;
		chunk.surfaces = 0;
		chunk.render_groups = 0;
	}

	void VoxelWorld::_free_collision(LoadedChunk &chunk)
	{
		_loaded_collision_boxes -= chunk.collision_boxes;
		_loaded_collision_shapes -= chunk.collision_shapes;
		_loaded_collision_triangles -= chunk.collision_triangles;
		if (chunk.body != nullptr)
		{
			if (chunk.body->get_parent() == this)
			{
				remove_child(chunk.body);
			}
			chunk.body->queue_free();
			chunk.body = nullptr;
		}
		chunk.collision_built = false;
		chunk.collision_signature = 0;
		chunk.collision_volume_version = 0;
		chunk.collision_spec_version = 0;
		chunk.collision_boxes = 0;
		chunk.collision_shapes = 0;
		chunk.collision_triangles = 0;
		chunk.collision_triangles_naive = 0;
	}

	void VoxelWorld::_apply_mesh(LoadedChunk &chunk, const ChunkCoord &coord, const MeshArrays &arrays)
	{
		_loaded_triangles -= chunk.triangles;
		chunk.triangles = 0;
		chunk.alpha_blend_triangles = 0;
		chunk.vertices = 0;
		chunk.surfaces = 0;
		chunk.render_groups = 0;
		if (arrays.empty())
		{
			if (chunk.mesh != nullptr)
			{
				if (chunk.mesh->get_parent() == this)
				{
					remove_child(chunk.mesh);
				}
				chunk.mesh->queue_free();
				chunk.mesh = nullptr;
			}
			return;
		}
		const godot::Vector3 origin(
			static_cast<float>(coord.x * _chunk_size) * _voxel_size,
			static_cast<float>(coord.y * _chunk_size) * _voxel_size,
			static_cast<float>(coord.z * _chunk_size) * _voxel_size);
		godot::Ref<godot::Mesh> mesh = mesh_from_arrays(arrays, _group_materials, _fallback_material);
		// Remesh reuses the chunk's MeshInstance3D instead of removing/recreating the node
		// on every edit or neighbour reconciliation.
		if (chunk.mesh == nullptr)
		{
			godot::MeshInstance3D *mesh_instance = memnew(godot::MeshInstance3D);
			mesh_instance->set_name("Chunk");
			add_child(mesh_instance);
			chunk.mesh = mesh_instance;
		}
		chunk.mesh->set_position(origin);
		chunk.mesh->set_mesh(mesh);
		int triangles = 0;
		int alpha_blend_triangles = 0;
		int vertices = 0;
		int surface_count = 0;
		for (const SurfaceArrays &surface_entry : arrays.surfaces)
		{
			const int vertex_count = static_cast<int>(surface_entry.vertices.size());
			if (vertex_count == 0)
			{
				continue;
			}
			const int triangle_count = vertex_count / 3;
			triangles += triangle_count;
			vertices += vertex_count;
			++surface_count;
			if (surface_entry.alpha_blend)
			{
				alpha_blend_triangles += triangle_count;
			}
		}
		chunk.triangles = triangles;
		chunk.alpha_blend_triangles = alpha_blend_triangles;
		chunk.vertices = vertices;
		chunk.surfaces = surface_count;
		chunk.render_groups = surface_count;
		_loaded_triangles += chunk.triangles;
	}

	bool VoxelWorld::_collision_current(const LoadedChunk &chunk) const noexcept
	{
		return chunk.collision_built && _collision_spec &&
				chunk.collision_volume_version == chunk.volume_version &&
				chunk.collision_spec_version == _collision_spec->version_hash;
	}

	void VoxelWorld::_apply_collision(LoadedChunk &chunk, const ChunkCoord &coord, const Volume &volume)
	{
		if (!_collision_enabled || !_collision_spec)
		{
			_free_collision(chunk);
			return;
		}
		const std::uint64_t spec_version = _collision_spec->version_hash;
		// Neighbour-driven remeshes do not change the volume: skip the signature hash and
		// reuse the existing collision body directly.
		if (_collision_current(chunk))
		{
			_collision_cache_hits += 1;
			return;
		}
		const std::uint64_t signature = collision_volume_signature(volume, *_collision_spec, _voxel_size);
		if (chunk.collision_built && chunk.collision_spec_version == spec_version && chunk.collision_signature == signature)
		{
			chunk.collision_volume_version = chunk.volume_version;
			_collision_cache_hits += 1;
			return;
		}
		const double start = now_ms();
		const CollisionBuildResult built = build_chunk_collision(volume, *_collision_spec, _voxel_size);
		_apply_collision_built(chunk, coord, built, signature, chunk.volume_version, spec_version, now_ms() - start);
	}

	void VoxelWorld::_apply_collision_built(
		LoadedChunk &chunk,
		const ChunkCoord &coord,
		const CollisionBuildResult &built,
		std::uint64_t signature,
		std::uint64_t volume_version,
		std::uint64_t spec_version,
		double build_ms)
	{
		_free_collision(chunk);
		_collision_build_ms = build_ms;
		_collision_builds += 1;
		chunk.collision_signature = signature;
		chunk.collision_built = true;
		chunk.collision_volume_version = volume_version;
		chunk.collision_spec_version = spec_version;
		chunk.collision_boxes = built.stats.boxes;
		chunk.collision_shapes = built.stats.shapes;
		chunk.collision_triangles = built.stats.triangles;
		chunk.collision_triangles_naive = built.stats.naive_triangles;
		if (built.boxes.empty() && built.concave_triangles.empty())
		{
			return;
		}
		const godot::Vector3 origin(
			static_cast<float>(coord.x * _chunk_size) * _voxel_size,
			static_cast<float>(coord.y * _chunk_size) * _voxel_size,
			static_cast<float>(coord.z * _chunk_size) * _voxel_size);
		godot::StaticBody3D *body = memnew(godot::StaticBody3D);
		body->set_name("ChunkCollision");
		body->set_collision_layer(1);
		body->set_collision_mask(0);
		body->set_position(origin);
		for (const CollisionBox &box : built.boxes)
		{
			const godot::Vector3 size = box.maximum - box.minimum;
			const std::array<float, 3> cache_key{size.x, size.y, size.z};
			auto cached = _box_shape_cache.find(cache_key);
			if (cached == _box_shape_cache.end())
			{
				godot::Ref<godot::BoxShape3D> box_ref;
				box_ref.instantiate();
				box_ref->set_size(size);
				cached = _box_shape_cache.emplace(cache_key, std::move(box_ref)).first;
			}
			godot::CollisionShape3D *collision = memnew(godot::CollisionShape3D);
			collision->set_shape(cached->second);
			collision->set_position((box.minimum + box.maximum) * 0.5f);
			body->add_child(collision);
		}
		if (!built.concave_triangles.empty())
		{
			godot::Ref<godot::ConcavePolygonShape3D> concave_ref;
			concave_ref.instantiate();
			godot::PackedVector3Array faces;
			faces.resize(static_cast<int64_t>(built.concave_triangles.size()));
			godot::Vector3 *faces_ptr = faces.ptrw();
			for (std::size_t i = 0; i < built.concave_triangles.size(); ++i)
			{
				faces_ptr[i] = built.concave_triangles[i];
			}
			concave_ref->set_faces(faces);
			godot::CollisionShape3D *collision = memnew(godot::CollisionShape3D);
			collision->set_shape(concave_ref);
			body->add_child(collision);
		}
		add_child(body);
		chunk.body = body;
		_loaded_collision_boxes += chunk.collision_boxes;
		_loaded_collision_shapes += chunk.collision_shapes;
		_loaded_collision_triangles += chunk.collision_triangles;
	}

	void VoxelWorld::_install_chunk(
		const ChunkCoord &coord,
		VolumePtr volume,
		const MeshArrays &arrays,
		const MeshStats &stats,
		const std::array<std::uint64_t, kDirectionCount> &seen_neighbour_versions)
	{
		(void)stats;
		if (_chunks.find(coord) != _chunks.end())
		{
			return;
		}
		LoadedChunk chunk;
		chunk.volume = volume;
		chunk.volume_version = ++_next_version;
		chunk.mesh_version = ++_next_version;
		chunk.boundary_solid = _compute_boundary_solid(*volume);
		_chunks.emplace(coord, std::move(chunk));
		LoadedChunk &stored = _chunks.find(coord)->second;
		_apply_mesh(stored, coord, arrays);
		_apply_collision(stored, coord, *stored.volume);
		_publish_snapshot(coord, stored.volume, stored.volume_version);
		emit_signal("chunk_loaded", godot::Vector3i(coord.x, coord.y, coord.z));
		_reconcile_loaded_chunk(coord, *stored.volume, seen_neighbour_versions);
	}

	void VoxelWorld::_install_chunk_async(
		const ChunkCoord &coord,
		VolumePtr volume,
		const std::array<std::uint64_t, kDirectionCount> &seen_neighbour_versions)
	{
		if (_chunks.find(coord) != _chunks.end())
		{
			return;
		}
		LoadedChunk chunk;
		chunk.volume = volume;
		chunk.volume_version = ++_next_version;
		chunk.mesh_version = ++_next_version;
		chunk.boundary_solid = _compute_boundary_solid(*volume);
		_chunks.emplace(coord, std::move(chunk));
		LoadedChunk &stored = _chunks.find(coord)->second;
		_publish_snapshot(coord, stored.volume, stored.volume_version);
		_queue_remesh(coord, -1000000);
		emit_signal("chunk_loaded", godot::Vector3i(coord.x, coord.y, coord.z));
		_reconcile_loaded_chunk(coord, *stored.volume, seen_neighbour_versions);
	}

	void VoxelWorld::_reconcile_loaded_chunk(
		const ChunkCoord &coord,
		const Volume &volume,
		const std::array<std::uint64_t, kDirectionCount> &seen_neighbour_versions)
	{
		(void)volume;
		const auto self_it = _chunks.find(coord);
		if (self_it == _chunks.end())
		{
			return;
		}
		const std::array<bool, kDirectionCount> &self_flags = self_it->second.boundary_solid;
		bool self_dirty = false;
		for (int direction = 0; direction < kDirectionCount; ++direction)
		{
			const ChunkCoord neighbour = _offset_coord(coord, direction);
			const auto it = _chunks.find(neighbour);
			if (it == _chunks.end())
			{
				continue;
			}
			if (!self_flags[static_cast<std::size_t>(direction)] ||
				!it->second.boundary_solid[static_cast<std::size_t>(opposite_dir(direction))])
			{
				continue;
			}
			// The neighbour's mesh may have been produced before this chunk existed.
			_queue_remesh(neighbour);
			if (seen_neighbour_versions[static_cast<std::size_t>(direction)] != it->second.volume_version)
			{
				self_dirty = true;
			}
		}
		if (self_dirty)
		{
			_queue_remesh(coord);
		}
	}

	void VoxelWorld::_queue_remesh(const ChunkCoord &coord, std::int64_t cost)
	{
		const auto it = _chunks.find(coord);
		if (it == _chunks.end())
		{
			return;
		}
		it->second.mesh_version = ++_next_version;
		MeshJob job;
		job.coord = coord;
		job.version = it->second.mesh_version;
		job.cost = cost;
		if (_collision_enabled && _collision_spec && !_collision_current(it->second))
		{
			job.build_collision = true;
			job.collision_spec = _collision_spec;
			job.voxel_size = _voxel_size;
		}
		{
			const std::lock_guard<std::mutex> lock(_mutex);
			VolumePtr target;
			std::array<VolumePtr, kDirectionCount> neighbour_volumes;
			_capture_target_locked(coord, target, neighbour_volumes);
			if (!target)
			{
				return;
			}
			job.target = std::move(target);
			job.neighbours = std::move(neighbour_volumes);
			const std::size_t before_replace = _jobs.size();
			std::erase_if(_jobs, [&coord](const MeshJob &queued) {
				return queued.coord == coord;
			});
			if (_jobs.size() == before_replace)
			{
				_pending_remesh += 1;
			}
			_jobs.push_back(std::move(job));
			std::make_heap(_jobs.begin(), _jobs.end(), &VoxelWorld::_job_lower_priority);
		}
		_cv.notify_all();
	}

	void VoxelWorld::_cancel_remesh_jobs(const std::set<ChunkCoord> &coords)
	{
		const std::lock_guard<std::mutex> lock(_mutex);
		const std::size_t before = _jobs.size();
		std::erase_if(_jobs, [&coords](const MeshJob &job) {
			return coords.find(job.coord) != coords.end();
		});
		const std::size_t removed = before - _jobs.size();
		if (removed > 0)
		{
			_pending_remesh = std::max(0, _pending_remesh - static_cast<int>(removed));
			if (!_jobs.empty())
			{
				std::make_heap(_jobs.begin(), _jobs.end(), &VoxelWorld::_job_lower_priority);
			}
		}
	}

	void VoxelWorld::_drain_completed()
	{
		std::vector<ChunkResult> results;
		{
			const std::lock_guard<std::mutex> lock(_mutex);
			results.swap(_completed);
			_pending_remesh = std::max(0, _pending_remesh - static_cast<int>(results.size()));
		}
		for (ChunkResult &result : results)
		{
			_accept_remeshed(std::move(result));
		}
	}

	void VoxelWorld::_accept_remeshed(ChunkResult &&result)
	{
		const auto it = _chunks.find(result.coord);
		if (it == _chunks.end())
		{
			return;
		}
		LoadedChunk &chunk = it->second;
		if (chunk.mesh_version != result.version)
		{
			return;
		}
		_apply_mesh(chunk, result.coord, result.arrays);
		if (chunk.volume)
		{
			if (!_collision_enabled || !_collision_spec)
			{
				_free_collision(chunk);
			}
			else if (_collision_current(chunk))
			{
				_collision_cache_hits += 1;
			}
			else if (result.has_collision)
			{
				_apply_collision_built(
					chunk,
					result.coord,
					result.collision,
					result.collision_signature,
					chunk.volume_version,
					_collision_spec->version_hash,
					result.collision_ms);
			}
			else
			{
				_apply_collision(chunk, result.coord, *chunk.volume);
			}
		}
		_record_mesh_stats(result.stats, result.mesh_ms);
		_remeshed_chunks += 1;
		emit_signal("chunk_remeshed", godot::Vector3i(result.coord.x, result.coord.y, result.coord.z));
	}

	std::array<bool, kDirectionCount> VoxelWorld::_compute_boundary_solid(const Volume &volume) const noexcept
	{
		std::array<bool, kDirectionCount> result{};
		for (int direction = 0; direction < kDirectionCount; ++direction)
		{
			result[static_cast<std::size_t>(direction)] = _boundary_layer_has_solid(volume, direction);
		}
		return result;
	}

	bool VoxelWorld::_boundary_layer_has_solid(const Volume &volume, int direction) const noexcept
	{
		const int dx = volume.size.x;
		const int dy = volume.size.y;
		const int dz = volume.size.z;
		if (dx <= 0 || dy <= 0 || dz <= 0 || volume.ids.empty())
		{
			return false;
		}
		const std::size_t stride_y = static_cast<std::size_t>(dx);
		const std::size_t stride_z = static_cast<std::size_t>(dx) * static_cast<std::size_t>(dy);
		switch (direction)
		{
		case DirPx:
		{
			const std::size_t x = static_cast<std::size_t>(dx - 1);
			for (int z = 0; z < dz; ++z)
			{
				for (int y = 0; y < dy; ++y)
				{
					if (volume.ids[x + static_cast<std::size_t>(y) * stride_y + static_cast<std::size_t>(z) * stride_z] != 0)
					{
						return true;
					}
				}
			}
			return false;
		}
		case DirNx:
		{
			for (int z = 0; z < dz; ++z)
			{
				for (int y = 0; y < dy; ++y)
				{
					if (volume.ids[static_cast<std::size_t>(y) * stride_y + static_cast<std::size_t>(z) * stride_z] != 0)
					{
						return true;
					}
				}
			}
			return false;
		}
		case DirPy:
		{
			const std::size_t y = static_cast<std::size_t>(dy - 1);
			for (int z = 0; z < dz; ++z)
			{
				const std::size_t base = y * stride_y + static_cast<std::size_t>(z) * stride_z;
				for (int x = 0; x < dx; ++x)
				{
					if (volume.ids[base + static_cast<std::size_t>(x)] != 0)
					{
						return true;
					}
				}
			}
			return false;
		}
		case DirNy:
		{
			for (int z = 0; z < dz; ++z)
			{
				const std::size_t base = static_cast<std::size_t>(z) * stride_z;
				for (int x = 0; x < dx; ++x)
				{
					if (volume.ids[base + static_cast<std::size_t>(x)] != 0)
					{
						return true;
					}
				}
			}
			return false;
		}
		case DirPz:
		{
			const std::size_t base = static_cast<std::size_t>(dz - 1) * stride_z;
			for (std::size_t i = 0; i < stride_z; ++i)
			{
				if (volume.ids[base + i] != 0)
				{
					return true;
				}
			}
			return false;
		}
		case DirNz:
		{
			for (std::size_t i = 0; i < stride_z; ++i)
			{
				if (volume.ids[i] != 0)
				{
					return true;
				}
			}
			return false;
		}
		default:
			return false;
		}
	}

	void VoxelWorld::_process(double delta)
	{
		(void)delta;
		if (_needs_restart)
		{
			_start_workers();
		}
		_drain_completed();
		_update_streaming();
	}

	// ==================================================================
	// Voxel edits
	// ==================================================================

	int VoxelWorld::_apply_edits(std::map<ChunkCoord, std::vector<LocalEdit>> &edits, std::vector<godot::Dictionary> *applied_edits)
	{
		std::set<ChunkCoord> dirty;
		int applied = 0;
		for (auto &[key, list] : edits)
		{
			const auto it = _chunks.find(key);
			if (it == _chunks.end())
			{
				continue;
			}
			LoadedChunk &chunk = it->second;
			const Volume &old_volume = *chunk.volume;
			auto new_volume = std::make_shared<Volume>(old_volume);
			bool changed = false;
			std::array<bool, kDirectionCount> touched{};
			const int max_x = old_volume.size.x - 1;
			const int max_y = old_volume.size.y - 1;
			const int max_z = old_volume.size.z - 1;
			for (const LocalEdit &edit : list)
			{
				if (!new_volume->in_bounds(edit.x, edit.y, edit.z))
				{
					continue;
				}
				++applied;
				const int index = new_volume->index(edit.x, edit.y, edit.z);
				const std::uint8_t new_orientation = edit.id == 0 ? 0 : static_cast<std::uint8_t>(edit.orientation & 7u);
				const std::uint8_t old_orientation = new_volume->orientations.empty()
													 ? 0
													 : static_cast<std::uint8_t>(new_volume->orientations[static_cast<std::size_t>(index)] & 7u);
				const std::int32_t old_id = new_volume->ids[static_cast<std::size_t>(index)];
				if (old_id != edit.id || old_orientation != new_orientation)
				{
					changed = true;
					if (edit.x == 0)
					{
						touched[DirNx] = true;
					}
					else if (edit.x == max_x)
					{
						touched[DirPx] = true;
					}
					if (edit.y == 0)
					{
						touched[DirNy] = true;
					}
					else if (edit.y == max_y)
					{
						touched[DirPy] = true;
					}
					if (edit.z == 0)
					{
						touched[DirNz] = true;
					}
					else if (edit.z == max_z)
					{
						touched[DirPz] = true;
					}
					if (applied_edits != nullptr)
					{
						godot::Dictionary entry;
						entry["cell"] = godot::Vector3i(key.x * _chunk_size + edit.x, key.y * _chunk_size + edit.y, key.z * _chunk_size + edit.z);
						entry["id"] = static_cast<int>(edit.id);
						entry["turns"] = edit.id == 0 ? 0 : static_cast<int>(new_orientation & 3u);
						entry["flip"] = edit.id != 0 && (new_orientation & 4u) != 0;
						applied_edits->push_back(entry);
					}
				}
				new_volume->set_oriented(edit.x, edit.y, edit.z, edit.id, new_orientation);
			}
			if (!changed)
			{
				continue;
			}
			// Only boundary planes actually touched by an edit can change neighbour occlusion;
			// interior edits no longer rescan all six boundary layers or remesh neighbours.
			const std::array<bool, kDirectionCount> old_has = chunk.boundary_solid;
			std::array<bool, kDirectionCount> new_has = chunk.boundary_solid;
			for (int direction = 0; direction < kDirectionCount; ++direction)
			{
				const std::size_t d = static_cast<std::size_t>(direction);
				if (touched[d])
				{
					new_has[d] = _boundary_layer_has_solid(*new_volume, direction);
				}
			}
			chunk.volume = new_volume;
			chunk.volume_version = ++_next_version;
			chunk.boundary_solid = new_has;
			_publish_snapshot(key, chunk.volume, chunk.volume_version);
			dirty.insert(key);
			for (int direction = 0; direction < kDirectionCount; ++direction)
			{
				const std::size_t d = static_cast<std::size_t>(direction);
				if (!touched[d] || (!old_has[d] && !new_has[d]))
				{
					continue;
				}
				const ChunkCoord neighbour = _offset_coord(key, direction);
				const auto neighbour_it = _chunks.find(neighbour);
				if (neighbour_it == _chunks.end())
				{
					continue;
				}
				if (neighbour_it->second.boundary_solid[static_cast<std::size_t>(opposite_dir(direction))])
				{
					dirty.insert(neighbour);
				}
			}
		}
		if (dirty.empty())
		{
			return applied;
		}
		_cancel_remesh_jobs(dirty);
		for (const ChunkCoord &coord : dirty)
		{
			const auto it = _chunks.find(coord);
			if (it != _chunks.end())
			{
				it->second.mesh_version = ++_next_version;
			}
		}
		for (const ChunkCoord &coord : dirty)
		{
			const auto it = _chunks.find(coord);
			if (it == _chunks.end())
			{
				continue;
			}
			LoadedChunk &chunk = it->second;
			VolumePtr target;
			std::array<VolumePtr, kDirectionCount> neighbour_volumes;
			{
				const std::lock_guard<std::mutex> lock(_mutex);
				_capture_target_locked(coord, target, neighbour_volumes);
			}
			if (!target)
			{
				continue;
			}
			NeighbourVolumes neighbours;
			neighbours.volumes = neighbour_volumes;
			MeshStats stats;
			const double start = now_ms();
			const MeshArrays arrays = _main_mesher->build(*target, neighbours, false, &stats);
			const double mesh_ms = now_ms() - start;
			_apply_mesh(chunk, coord, arrays);
			_apply_collision(chunk, coord, *chunk.volume);
			_record_mesh_stats(stats, mesh_ms);
		}
		return applied;
	}

	bool VoxelWorld::set_voxel(const godot::Vector3i &global_cell, int id)
	{
		return set_voxel_oriented(global_cell, id, 0, false);
	}

	bool VoxelWorld::set_voxel_oriented(const godot::Vector3i &global_cell, int id, int horizontal_turns, bool vertical_flip)
	{
		const ChunkCoord key = _chunk_coord_for_cell(global_cell);
		const auto it = _chunks.find(key);
		if (it == _chunks.end())
		{
			return false;
		}
		const godot::Vector3i local(
			global_cell.x - key.x * _chunk_size,
			global_cell.y - key.y * _chunk_size,
			global_cell.z - key.z * _chunk_size);
		if (!it->second.volume->in_bounds(local.x, local.y, local.z))
		{
			return false;
		}
		const int turns = ((horizontal_turns % 4) + 4) % 4;
		LocalEdit edit;
		edit.x = local.x;
		edit.y = local.y;
		edit.z = local.z;
		edit.id = id;
		edit.orientation = static_cast<std::uint8_t>(turns | (vertical_flip ? 4 : 0));
		std::map<ChunkCoord, std::vector<LocalEdit>> edits;
		edits[key].push_back(edit);
		std::vector<godot::Dictionary> applied_edits;
		const int applied = _apply_edits(edits, &applied_edits);
		if (applied > 0)
		{
			emit_signal("voxel_changed", global_cell, id);
		}
		if (!applied_edits.empty())
		{
			godot::Array changes;
			for (const godot::Dictionary &entry : applied_edits)
			{
				changes.push_back(entry);
			}
			emit_signal("edits_applied", changes);
		}
		return applied > 0;
	}

	int VoxelWorld::apply_voxel_edits(const godot::Array &edits)
	{
		std::map<ChunkCoord, std::vector<LocalEdit>> grouped;
		for (int64_t i = 0; i < edits.size(); ++i)
		{
			if (edits[i].get_type() != godot::Variant::DICTIONARY)
			{
				continue;
			}
			const godot::Dictionary edit = edits[i];
			if (!edit.has("cell") || !edit.has("id"))
			{
				continue;
			}
			const godot::Vector3i cell = edit["cell"];
			const int id = static_cast<int>(edit["id"]);
			const int turns = edit.has("turns") ? static_cast<int>(edit["turns"]) : 0;
			const bool flip = edit.has("flip") ? static_cast<bool>(edit["flip"]) : false;
			const ChunkCoord key = _chunk_coord_for_cell(cell);
			const auto it = _chunks.find(key);
			if (it == _chunks.end())
			{
				continue;
			}
			const godot::Vector3i local(
				cell.x - key.x * _chunk_size,
				cell.y - key.y * _chunk_size,
				cell.z - key.z * _chunk_size);
			if (!it->second.volume->in_bounds(local.x, local.y, local.z))
			{
				continue;
			}
			const int clamped_turns = ((turns % 4) + 4) % 4;
			LocalEdit local_edit;
			local_edit.x = local.x;
			local_edit.y = local.y;
			local_edit.z = local.z;
			local_edit.id = id;
			local_edit.orientation = static_cast<std::uint8_t>(clamped_turns | (flip ? 4 : 0));
			grouped[key].push_back(local_edit);
		}
		std::vector<godot::Dictionary> applied_edits;
		const int applied = _apply_edits(grouped, &applied_edits);
		if (applied > 0)
		{
			emit_signal("voxels_changed", applied);
		}
		if (!applied_edits.empty())
		{
			godot::Array changes;
			for (const godot::Dictionary &entry : applied_edits)
			{
				changes.push_back(entry);
			}
			emit_signal("edits_applied", changes);
		}
		return applied;
	}

	// ==================================================================
	// Queries / stats
	// ==================================================================

	godot::Dictionary VoxelWorld::get_stats() const
	{
		int pending_remesh = 0;
		{
			const std::lock_guard<std::mutex> lock(_mutex);
			pending_remesh = _pending_remesh;
		}
		godot::Dictionary stats;
		stats["loaded_chunks"] = static_cast<int>(_chunks.size());
		stats["remeshed_chunks"] = _remeshed_chunks;
		stats["loaded_triangles"] = _loaded_triangles;
		stats["view_distance"] = _view_distance;
		stats["vertical_radius"] = _vertical_radius;
		stats["chunk_size"] = _chunk_size;
		stats["last_mesh_ms"] = _last_mesh_ms;
		stats["worker_threads"] = static_cast<int>(_workers.size());
		stats["stream_observers"] = static_cast<int>(_observers.size() + (_local_observer_enabled ? 1 : 0));
		stats["local_observer_enabled"] = _local_observer_enabled;
		stats["wanted_chunks"] = static_cast<int>(_wanted_costs.size());
		stats["pending_remesh"] = pending_remesh;
		stats["requested_chunks"] = static_cast<int>(_requested.size());
		if (_worker_cache)
		{
			stats["occlusion_cache_entries"] = static_cast<int64_t>(_worker_cache->entry_count());
			stats["occlusion_cache_hits"] = static_cast<int64_t>(_worker_cache->hits());
			stats["occlusion_cache_misses"] = static_cast<int64_t>(_worker_cache->misses());
		}
		else
		{
			stats["occlusion_cache_entries"] = 0;
			stats["occlusion_cache_hits"] = 0;
			stats["occlusion_cache_misses"] = 0;
		}
		stats["last_mesh_stats"] = mesh_stats_to_dict(_last_mesh_stats);
		stats["total_outer_faces_emitted"] = static_cast<int64_t>(_total_mesh_stats.outer_faces_emitted);
		stats["total_outer_faces_clipped"] = static_cast<int64_t>(_total_mesh_stats.outer_faces_clipped);
		stats["total_outer_faces_fully_occluded"] = static_cast<int64_t>(_total_mesh_stats.outer_faces_fully_occluded);
		stats["total_inner_skipped_closed"] = static_cast<int64_t>(_total_mesh_stats.inner_skipped_closed);
		stats["total_isolated_cells"] = static_cast<int64_t>(_total_mesh_stats.isolated_cells);
		stats["total_occlusion_local_hits"] = static_cast<int64_t>(_total_mesh_stats.occlusion_local_hits);
		stats["total_template_builds"] = static_cast<int64_t>(_total_mesh_stats.template_builds);
		stats["total_triangles_built"] = static_cast<int64_t>(_total_mesh_stats.triangles);
		stats["total_surfaces_built"] = static_cast<int64_t>(_total_mesh_stats.surfaces);
		stats["collision_builds"] = _collision_builds;
		stats["collision_cache_hits"] = _collision_cache_hits;
		stats["collision_build_ms"] = _collision_build_ms;
		stats["loaded_collision_boxes"] = _loaded_collision_boxes;
		stats["loaded_collision_shapes"] = _loaded_collision_shapes;
		stats["loaded_collision_triangles"] = _loaded_collision_triangles;
		return stats;
	}

	godot::Dictionary VoxelWorld::get_chunk_info(const godot::Vector3i &chunk_coord) const
	{
		godot::Dictionary info;
		const auto it = _chunks.find({chunk_coord.x, chunk_coord.y, chunk_coord.z});
		info["loaded"] = it != _chunks.end();
		if (it != _chunks.end())
		{
			const LoadedChunk &chunk = it->second;
			info["triangles"] = chunk.triangles;
			info["alpha_blend_triangles"] = chunk.alpha_blend_triangles;
			info["vertices"] = chunk.vertices;
			info["surfaces"] = chunk.surfaces;
			info["render_groups"] = chunk.render_groups;
			info["volume_version"] = static_cast<int64_t>(chunk.volume_version);
			info["mesh_version"] = static_cast<int64_t>(chunk.mesh_version);
			info["has_mesh"] = chunk.mesh != nullptr;
			info["has_collision"] = chunk.body != nullptr;
			info["collision_built"] = chunk.collision_built;
			info["collision_boxes"] = chunk.collision_boxes;
			info["collision_shapes"] = chunk.collision_shapes;
			info["collision_triangles"] = chunk.collision_triangles;
			info["collision_triangles_naive"] = chunk.collision_triangles_naive;
			info["collision_signature"] = static_cast<int64_t>(chunk.collision_signature);
		}
		return info;
	}

	bool VoxelWorld::is_chunk_loaded(const godot::Vector3i &chunk_coord) const
	{
		return _chunks.find({chunk_coord.x, chunk_coord.y, chunk_coord.z}) != _chunks.end();
	}

	int VoxelWorld::get_voxel(const godot::Vector3i &global_cell) const
	{
		const ChunkCoord key = _chunk_coord_for_cell(global_cell);
		const auto it = _chunks.find(key);
		if (it == _chunks.end())
		{
			return 0;
		}
		const godot::Vector3i local(
			global_cell.x - key.x * _chunk_size,
			global_cell.y - key.y * _chunk_size,
			global_cell.z - key.z * _chunk_size);
		return it->second.volume->at(local.x, local.y, local.z);
	}

	int VoxelWorld::get_voxel_orientation(const godot::Vector3i &global_cell) const
	{
		const ChunkCoord key = _chunk_coord_for_cell(global_cell);
		const auto it = _chunks.find(key);
		if (it == _chunks.end())
		{
			return 0;
		}
		const godot::Vector3i local(
			global_cell.x - key.x * _chunk_size,
			global_cell.y - key.y * _chunk_size,
			global_cell.z - key.z * _chunk_size);
		return it->second.volume->orientation_at(local.x, local.y, local.z);
	}

	godot::PackedStringArray VoxelWorld::get_voxel_tags(const godot::Vector3i &global_cell) const
	{
		const int id = get_voxel(global_cell);
		if (id == 0 || _registry.is_null())
		{
			return {};
		}
		const godot::Ref<VoxelDefinition> definition = _registry->get_definition(id);
		if (definition.is_null())
		{
			return {};
		}
		return definition->get_tags();
	}

	bool VoxelWorld::has_voxel_tag(const godot::Vector3i &global_cell, const godot::String &tag) const
	{
		const godot::PackedStringArray tags = get_voxel_tags(global_cell);
		for (int64_t i = 0; i < tags.size(); ++i)
		{
			if (tags[i] == tag)
			{
				return true;
			}
		}
		return false;
	}

	godot::Dictionary VoxelWorld::raycast_voxel(const godot::Vector3 &from, const godot::Vector3 &direction, float max_distance, const godot::Callable &filter) const
	{
		godot::Dictionary result;
		result["hit"] = false;
		if (direction.length_squared() < 1.0e-8f || max_distance <= 0.0f)
		{
			return result;
		}
		const godot::Vector3 dir = direction.normalized();
		const godot::Vector3 start = from / _voxel_size;
		godot::Vector3i cell(
			static_cast<int>(std::floor(start.x)),
			static_cast<int>(std::floor(start.y)),
			static_cast<int>(std::floor(start.z)));
		const godot::Vector3i step(
			dir.x > 0.0f ? 1 : (dir.x < 0.0f ? -1 : 0),
			dir.y > 0.0f ? 1 : (dir.y < 0.0f ? -1 : 0),
			dir.z > 0.0f ? 1 : (dir.z < 0.0f ? -1 : 0));
		const auto axis_setup = [&](float origin, float d, int cell_i, int sign, float &t_max, float &t_delta) {
			if (std::abs(d) < 1.0e-8f)
			{
				t_max = std::numeric_limits<float>::infinity();
				t_delta = std::numeric_limits<float>::infinity();
				return;
			}
			const float boundary = static_cast<float>(cell_i + (sign > 0 ? 1 : 0));
			t_max = (boundary - origin) / d;
			t_delta = static_cast<float>(sign) / d;
		};
		float t_max_x = 0.0f;
		float t_max_y = 0.0f;
		float t_max_z = 0.0f;
		float t_delta_x = 0.0f;
		float t_delta_y = 0.0f;
		float t_delta_z = 0.0f;
		axis_setup(start.x, dir.x, cell.x, step.x, t_max_x, t_delta_x);
		axis_setup(start.y, dir.y, cell.y, step.y, t_max_y, t_delta_y);
		axis_setup(start.z, dir.z, cell.z, step.z, t_max_z, t_delta_z);
		const bool has_filter = filter.is_valid();
		const auto tags_for = [&](int id) -> godot::PackedStringArray {
			if (id == 0 || _registry.is_null())
			{
				return {};
			}
			const godot::Ref<VoxelDefinition> definition = _registry->get_definition(id);
			return definition.is_valid() ? definition->get_tags() : godot::PackedStringArray();
		};
		const auto accept = [&](const godot::Vector3i &candidate, int id) -> bool {
			if (id == 0)
			{
				return false;
			}
			if (!has_filter)
			{
				return true;
			}
			const godot::PackedStringArray tags = tags_for(id);
			const godot::Variant filter_result = filter.call(candidate, id, tags);
			return filter_result.get_type() == godot::Variant::BOOL && static_cast<bool>(filter_result);
		};
		const auto make_hit = [&](const godot::Vector3i &hit_cell, int id, const godot::Vector3i &normal, float distance) -> godot::Dictionary {
			godot::Dictionary hit;
			hit["hit"] = true;
			hit["cell"] = hit_cell;
			hit["normal"] = normal;
			hit["distance"] = distance;
			hit["voxel_id"] = id;
			hit["tags"] = tags_for(id);
			return hit;
		};
		// Starting cell (inside a voxel) is filtered too.
		const int start_id = get_voxel(cell);
		if (accept(cell, start_id))
		{
			return make_hit(cell, start_id, godot::Vector3i(0, 0, 0), 0.0f);
		}
		const float max_t = max_distance / _voxel_size;
		float t = 0.0f;
		godot::Vector3i normal(0, 0, 0);
		for (int guard = 0; guard < 4096 && t <= max_t; ++guard)
		{
			if (t_max_x <= t_max_y && t_max_x <= t_max_z)
			{
				t = t_max_x;
				t_max_x += t_delta_x;
				cell.x += step.x;
				normal = godot::Vector3i(-step.x, 0, 0);
			}
			else if (t_max_y <= t_max_z)
			{
				t = t_max_y;
				t_max_y += t_delta_y;
				cell.y += step.y;
				normal = godot::Vector3i(0, -step.y, 0);
			}
			else
			{
				t = t_max_z;
				t_max_z += t_delta_z;
				cell.z += step.z;
				normal = godot::Vector3i(0, 0, -step.z);
			}
			if (t > max_t)
			{
				break;
			}
			const int id = get_voxel(cell);
			if (accept(cell, id))
			{
				return make_hit(cell, id, normal, t * _voxel_size);
			}
		}
		return result;
	}
}
