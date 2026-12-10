#pragma once
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <span>
#include <vector>
#include "rendering/engine/skybox.hpp"
namespace vlr {
	class DaylightSky final : public spk::Texture
	{
		static float smooth(float value) noexcept
        {
            value=std::clamp(value,0.f,1.f);
            return value*value*(3.f-2.f*value);
        }
    public:
		static constexpr std::uint32_t FaceSize = 256;

		DaylightSky()
		{
			constexpr std::uint32_t Width = FaceSize * spk::Skybox::FaceCount;
			std::vector<std::uint8_t> pixels(Width * FaceSize * 4);
			for (std::uint32_t face = 0; face < spk::Skybox::FaceCount; ++face)
			{
				for (std::uint32_t y = 0; y < FaceSize; ++y)
				{
					for (std::uint32_t x = 0; x < FaceSize; ++x)
					{
						const float u = 2.0f * (static_cast<float>(x) + 0.5f) / FaceSize - 1.0f;
						const float v = 1.0f - 2.0f * (static_cast<float>(y) + 0.5f) / FaceSize;
						const std::array<spk::Vector3, 6> directions{{{1, v, -u}, {-1, v, u}, {u, 1, v}, {u, -1, -v}, {-u, v, 1}, {u, v, -1}}};
						const auto &direction = directions[face];
						const float length = std::sqrt(direction.x * direction.x + direction.y * direction.y + direction.z * direction.z);
						const float altitude = direction.y / length;
						const float elevation = std::sqrt(std::max(0.0f, altitude));
						const float below = smooth(std::max(0.0f, -altitude));
						const float cloudField = std::sin(13.0f * direction.x / length + 3.0f * std::sin(11.0f * direction.z / length)) + 0.55f * std::sin(21.0f * direction.z / length - 6.0f * altitude);
						const float cloud = 0.55f * smooth((cloudField - 0.7f) / 0.65f) * smooth(altitude * 5.0f) * (1.0f - smooth((altitude - 0.65f) / 0.35f));
						const std::array<float, 3> horizon{185.0f, 217.0f, 246.0f};
						const std::array<float, 3> zenith{34.0f, 105.0f, 210.0f};
						const std::array<float, 3> nadir{150.0f, 174.0f, 191.0f};
						const auto index = (y * Width + face * FaceSize + x) * 4;
						for (std::size_t channel = 0; channel < horizon.size(); ++channel)
						{
							const float sky = horizon[channel] + (zenith[channel] - horizon[channel]) * elevation + (nadir[channel] - horizon[channel]) * below;
							pixels[index + channel] = static_cast<std::uint8_t>(sky + (250.0f - sky) * cloud);
						}
						pixels[index + 3] = 255;
					}
				}
			}
			setPixels(std::span<const std::uint8_t>(pixels), {Width, FaceSize}, Format::RGBA);
			validate();
		}

		void bind(spk::Skybox &skybox) const
		{
			for (std::uint32_t face = 0; face < spk::Skybox::FaceCount; ++face)
			{
				spk::Material::Builder material;
				material.add("albedo", *this, spk::Texture::Section::fromPixels(size(), {face * FaceSize, 0}, {FaceSize, FaceSize}));
				skybox.setMaterial(static_cast<spk::Skybox::Face>(face), material.build());
			}
		}
	};


}
