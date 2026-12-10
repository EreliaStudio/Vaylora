#include <gtest/gtest.h>
#include <chrono>
#include <stdexcept>
#include "movement/grid_movement.hpp"

using namespace std::chrono_literals;

TEST(GridMovement, StartsAndCompletesAtFixedDuration)
{
    vlr::GridMovement movement;
    EXPECT_FALSE(movement.isMoving());
    movement.start({0,0,0},{1,0,0},250ms);
    EXPECT_TRUE(movement.isMoving());
    EXPECT_FLOAT_EQ(movement.progress(),0.f);
    movement.advance(100ms);
    EXPECT_NEAR(movement.progress(),0.4f,0.0001f);
    movement.advance(150ms);
    EXPECT_FALSE(movement.isMoving());
    EXPECT_FLOAT_EQ(movement.progress(),1.f);
    EXPECT_EQ(movement.sourceCell().x,0);
    EXPECT_EQ(movement.targetCell().x,1);
}

TEST(GridMovement, RejectsInvalidAndConcurrentMovement)
{
    vlr::GridMovement movement;
    EXPECT_THROW(movement.start({},{},0ms),std::invalid_argument);
    movement.start({0,0,0},{0,0,1},100ms);
    EXPECT_THROW(movement.start({},{},100ms),std::invalid_argument);
    movement.advance(-50ms);
    EXPECT_FLOAT_EQ(movement.progress(),0.f);
    movement.advance(200ms);
    EXPECT_FALSE(movement.isMoving());
    movement.start({0,0,1},{0,0,2},100ms);
    EXPECT_TRUE(movement.isMoving());
}
