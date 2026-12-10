#include "movement/grid_movement.hpp"
#include <chrono>
#include <gtest/gtest.h>
#include <stdexcept>

using namespace std::chrono_literals;

namespace
{
	spk::Vector3 flatCell(int x, int z)
	{
		return {x + .5f, 0.f, z + .5f};
	}
}

TEST(GridMovement, StartsAndCompletesAtConfiguredDuration)
{
	vlr::GridMovement movement(250ms);
	EXPECT_FALSE(movement.isMoving());
	movement.start(flatCell(0, 0), flatCell(1, 0));
	EXPECT_TRUE(movement.isMoving());
	EXPECT_FLOAT_EQ(movement.progress(), 0.f);
	EXPECT_EQ(movement.advance(100ms), 0ms);
	EXPECT_NEAR(movement.progress(), 0.4f, 0.0001f);
	EXPECT_EQ(movement.advance(150ms), 0ms);
	EXPECT_FALSE(movement.isMoving());
	EXPECT_FLOAT_EQ(movement.progress(), 1.f);
	EXPECT_EQ(movement.source(), flatCell(0, 0));
	EXPECT_EQ(movement.target(), flatCell(1, 0));
}

TEST(GridMovement, RejectsInvalidAndConcurrentMovement)
{
	EXPECT_THROW(vlr::GridMovement(0ms), std::invalid_argument);
	vlr::GridMovement movement(100ms);
	EXPECT_THROW(movement.setMoveSpeed(-1ms), std::invalid_argument);
	movement.start(flatCell(0, 0), flatCell(0, 1));
	EXPECT_THROW(movement.start({}, {}), std::invalid_argument);
	EXPECT_EQ(movement.advance(-50ms), 0ms);
	EXPECT_FLOAT_EQ(movement.progress(), 0.f);
	EXPECT_EQ(movement.advance(200ms), 100ms);
	EXPECT_FALSE(movement.isMoving());
	movement.start(flatCell(0, 1), flatCell(0, 2));
	EXPECT_TRUE(movement.isMoving());
}

TEST(GridMovement, DifferentObjectsHaveIndependentMoveSpeeds)
{
	vlr::GridMovement fast(125ms), slow(500ms);
	fast.start(flatCell(0, 0), flatCell(1, 0));
	slow.start(flatCell(0, 0), flatCell(1, 0));
	fast.advance(100ms);
	slow.advance(100ms);
	EXPECT_FLOAT_EQ(fast.progress(), 0.8f);
	EXPECT_FLOAT_EQ(slow.progress(), 0.2f);
	fast.setMoveSpeed(400ms);
	EXPECT_EQ(fast.moveSpeed(), 400ms);
	EXPECT_EQ(fast.advance(25ms), 0ms);
	EXPECT_FALSE(fast.isMoving());
	fast.start(flatCell(1, 0), flatCell(2, 0));
	fast.advance(100ms);
	EXPECT_FLOAT_EQ(fast.progress(), 0.25f);
}

TEST(GridMovement, IrregularUpdatesPreserveTimeAcrossCellBoundaries)
{
	vlr::GridMovement movement(250ms);
	movement.start(flatCell(0, 0), flatCell(1, 0));
	EXPECT_EQ(movement.advance(17ms), 0ms);
	EXPECT_FLOAT_EQ(movement.progress(), 0.068f);
	EXPECT_EQ(movement.advance(220ms), 0ms);
	EXPECT_FLOAT_EQ(movement.progress(), 0.948f);
	auto remaining = movement.advance(20ms);
	EXPECT_EQ(remaining, 7ms);
	EXPECT_FALSE(movement.isMoving());
	movement.start(flatCell(1, 0), flatCell(2, 0));
	EXPECT_EQ(movement.advance(remaining), 0ms);
	EXPECT_FLOAT_EQ(movement.progress(), 0.028f);
	remaining = movement.advance(493ms);
	EXPECT_EQ(remaining, 250ms);
	movement.start(flatCell(2, 0), flatCell(3, 0));
	EXPECT_EQ(movement.advance(remaining), 0ms);
	EXPECT_FALSE(movement.isMoving());
	EXPECT_FLOAT_EQ(movement.progress(), 1.f);
}

TEST(GridMovement, InterpolatesDirectlyBetweenWorldPositions)
{
	vlr::GridMovement movement(250ms);
	const spk::Vector3 source{2.25f, 0.f, 3.75f};
	const spk::Vector3 target{3.75f, 1.f, 3.25f};
	movement.start(source, target);
	EXPECT_EQ(movement.source(), source);
	EXPECT_EQ(movement.target(), target);
	EXPECT_EQ(movement.position(), source);
	movement.advance(125ms);
	EXPECT_EQ(movement.position(), (spk::Vector3{3.f, .5f, 3.5f}));
	movement.advance(50ms);
	EXPECT_NEAR(movement.position().x, 3.3f, .000001f);
	EXPECT_NEAR(movement.position().y, .7f, .000001f);
	EXPECT_NEAR(movement.position().z, 3.4f, .000001f);
	movement.advance(75ms);
	EXPECT_EQ(movement.position(), target);
}
