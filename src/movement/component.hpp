#pragma once
#include "engine/component3d.hpp"
#include "engine/transform3d.hpp"
#include "movement/info.hpp"
#include "services/event_center.hpp"
#include <algorithm>
#include <stdexcept>

namespace vlr::Movement
{
	class System;

	class Component final : public spk::Component3D
	{
		friend class System;

		const Info &_info;
		spk::Vector3 _source{};
		spk::Vector3 _target{};
		Duration _duration{};
		Duration _elapsed{};
		Event _event{};

		void start(const spk::Vector3Int &source, const spk::Vector3Int &destination, const spk::Vector3 &target)
		{
			if (moving())
			{
				throw std::logic_error("Entity is already moving");
			}
			_source = owner()->transform().position();
			_target = target;
			_duration = _info.moveSpeed();
			_elapsed = Duration::zero();
			_event = {owner(), source, destination};
			Services::EventCenter::EntityMovementStarted.triggerAll(_event);
		}

		void reset() noexcept
		{
			_duration = Duration::zero();
			_elapsed = Duration::zero();
			_event = {};
		}

		// Return unconsumed time so the system can authorize another step.
		Duration advance(Duration delta)
		{
			if (delta <= Duration::zero())
			{
				return Duration::zero();
			}
			if (!moving())
			{
				return delta;
			}
			const auto consumed = std::min(delta, _duration - _elapsed);
			_elapsed += consumed;
			owner()->transform().place(moving() ? spk::Vector3::lerp(_source, _target, progress()) : _target);
			if (!moving())
			{
				Services::EventCenter::EntityMovementFinished.triggerAll(_event);
			}
			return delta - consumed;
		}

	public:
		explicit Component(const Info &info) :
			spk::Component3D("Movement component"),
			_info(info)
		{
		}
		[[nodiscard]] const Info &info() const noexcept
		{
			return _info;
		}
		[[nodiscard]] bool moving() const noexcept
		{
			return _elapsed < _duration;
		}
		[[nodiscard]] float progress() const noexcept
		{
			return moving() ? static_cast<float>(static_cast<double>(_elapsed.count()) / static_cast<double>(_duration.count())) : 1.f;
		}
	};
}
