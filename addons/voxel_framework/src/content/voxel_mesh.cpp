#include "voxel_mesh.hpp"

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <limits>

namespace vx
{
	namespace
	{
		const DirectionInfo Directions[6] = {
			// +X : v0=(1,0,1), v1=(1,0,0), v2=(1,1,0), v3=(1,1,1)
			{1, 0, 0, {1, 0, 0}, {{1, 0, 1}, {1, 0, 0}, {1, 1, 0}, {1, 1, 1}}},
			// -X : v0=(0,0,0), v1=(0,0,1), v2=(0,1,1), v3=(0,1,0)
			{-1, 0, 0, {-1, 0, 0}, {{0, 0, 0}, {0, 0, 1}, {0, 1, 1}, {0, 1, 0}}},
			// +Y : v0=(0,1,1), v1=(1,1,1), v2=(1,1,0), v3=(0,1,0)
			{0, 1, 0, {0, 1, 0}, {{0, 1, 1}, {1, 1, 1}, {1, 1, 0}, {0, 1, 0}}},
			// -Y : v0=(0,0,0), v1=(1,0,0), v2=(1,0,1), v3=(0,0,1)
			{0, -1, 0, {0, -1, 0}, {{0, 0, 0}, {1, 0, 0}, {1, 0, 1}, {0, 0, 1}}},
			// +Z : v0=(0,0,1), v1=(1,0,1), v2=(1,1,1), v3=(0,1,1)
			{0, 0, 1, {0, 0, 1}, {{0, 0, 1}, {1, 0, 1}, {1, 1, 1}, {0, 1, 1}}},
			// -Z : v0=(1,0,0), v1=(0,0,0), v2=(0,1,0), v3=(1,1,0)
			{0, 0, -1, {0, 0, -1}, {{1, 0, 0}, {0, 0, 0}, {0, 1, 0}, {1, 1, 0}}},
		};

		const std::array<Vector2, 4> QuadUvs = {{{0, 1}, {1, 1}, {1, 0}, {0, 0}}};

		constexpr std::size_t kFastLookupLimit = 4096;
	}

	const DirectionInfo &direction_info(int direction) noexcept
	{
		return Directions[static_cast<std::size_t>(direction % 6)];
	}

	const std::array<Vector2, 4> &quad_uvs() noexcept
	{
		return QuadUvs;
	}

	void MeshSpec::finalize(ShapeDefinition fallback, std::int32_t group_count)
	{
		render_group_count = std::max<std::int32_t>(0, group_count);
		std::stable_sort(shapes.begin(), shapes.end(), [](const ShapeDefinition &a, const ShapeDefinition &b) {
			return a.id < b.id;
		});
		shape_index.clear();
		shape_index.reserve(shapes.size() + 1);
		int32_t max_id = -1;
		for (std::size_t i = 0; i < shapes.size(); ++i)
		{
			shapes[i].index = static_cast<std::uint32_t>(i);
			shape_index.emplace(shapes[i].id, static_cast<std::uint32_t>(i));
			max_id = std::max(max_id, shapes[i].id);
		}
		fallback.id = 0;
		fallback.index = static_cast<std::uint32_t>(shapes.size());
		fallback.render_group = render_group_count;
		fallback.alpha_blend = false;
		shapes.push_back(std::move(fallback));
		const std::size_t lookup_size = max_id >= 0
											? std::min<std::size_t>(kFastLookupLimit, static_cast<std::size_t>(max_id) + 1)
											: 0;
		fast_lookup.assign(lookup_size, nullptr);
		for (std::size_t i = 0; i + 1 < shapes.size(); ++i)
		{
			const ShapeDefinition &shape = shapes[i];
			if (shape.id > 0 && static_cast<std::size_t>(shape.id) < lookup_size)
			{
				fast_lookup[static_cast<std::size_t>(shape.id)] = &shape;
			}
		}
	}

	const ShapeDefinition *MeshSpec::find_shape(int32_t id) const noexcept
	{
		if (id <= 0 || shapes.size() <= 1)
		{
			return nullptr;
		}
		if (static_cast<std::size_t>(id) < fast_lookup.size())
		{
			const ShapeDefinition *fast = fast_lookup[static_cast<std::size_t>(id)];
			if (fast != nullptr)
			{
				return fast;
			}
		}
		if (static_cast<std::size_t>(id) < kFastLookupLimit)
		{
			return nullptr;
		}
		const auto it = shape_index.find(id);
		return it == shape_index.end() ? nullptr : &shapes[it->second];
	}

	bool MeshSpec::is_full_cube(int32_t id) const noexcept
	{
		const ShapeDefinition *shape = find_shape(id);
		if (shape == nullptr)
		{
			return true;
		}
		return shape->orientations[0].is_full_cube;
	}

	Vector3 polygon_normal(const std::vector<Vector3> &polygon)
	{
		if (polygon.size() < 3)
		{
			return {0, 1, 0};
		}
		Vector3 normal{};
		const std::size_t count = polygon.size();
		for (std::size_t i = 0; i < count; ++i)
		{
			const Vector3 &a = polygon[i];
			const Vector3 &b = polygon[(i + 1) % count];
			normal.x += (a.y - b.y) * (a.z + b.z);
			normal.y += (a.z - b.z) * (a.x + b.x);
			normal.z += (a.x - b.x) * (a.y + b.y);
		}
		const float length = normal.length();
		if (length <= 1.0e-9f)
		{
			return {0, 1, 0};
		}
		return normal / length;
	}

	std::uint64_t volume_hash(const Volume &volume)
	{
		std::uint64_t hash = 1469598103934665603ull;
		const auto mix = [&hash](std::uint64_t value) {
			for (int byte = 0; byte < 8; ++byte)
			{
				hash ^= (value >> (byte * 8)) & 0xffu;
				hash *= 1099511628211ull;
			}
		};
		mix(static_cast<std::uint64_t>(static_cast<std::uint32_t>(volume.size.x)));
		mix(static_cast<std::uint64_t>(static_cast<std::uint32_t>(volume.size.y)));
		mix(static_cast<std::uint64_t>(static_cast<std::uint32_t>(volume.size.z)));
		for (std::size_t i = 0; i < volume.ids.size(); ++i)
		{
			const std::uint64_t orientation = i < volume.orientations.size() ? static_cast<std::uint64_t>(volume.orientations[i] & 7u) : 0u;
			mix(static_cast<std::uint64_t>(static_cast<std::uint32_t>(volume.ids[i])) | (orientation << 32));
		}
		return hash;
	}

	std::string hex_hash(std::uint64_t value)
	{
		char buffer[32]{};
		std::snprintf(buffer, sizeof(buffer), "%016llx", static_cast<unsigned long long>(value));
		return std::string(buffer);
	}
}
