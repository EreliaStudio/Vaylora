#include <gtest/gtest.h>
#include "navigation/traversal_surface.hpp"

TEST(TraversalSurface, FlatGroundSupportsCardinalMoves)
{
    const auto target=vlr::TraversalSurface::destination({0.5f,0.f,0.5f},1,0);
    ASSERT_TRUE(target.has_value());
    EXPECT_FLOAT_EQ(target->x,1.5f);
    EXPECT_FLOAT_EQ(target->y,0.f);
    EXPECT_FLOAT_EQ(target->z,0.5f);
}

TEST(TraversalSurface, RejectsDiagonalAndOutOfBounds)
{
    EXPECT_FALSE(vlr::TraversalSurface::destination({0.5f,0.f,0.5f},1,1));
    EXPECT_FALSE(vlr::TraversalSurface::destination({15.5f,0.f,0.5f},1,0));
    EXPECT_FALSE(vlr::TraversalSurface::destination({-15.5f,0.f,0.5f},-1,0));
}

TEST(TraversalSurface, RejectsWall)
{
    EXPECT_FALSE(vlr::TraversalSurface::destination({13.5f,0.f,6.5f},1,0));
}

TEST(TraversalSurface, AllowsHalfHeightChange)
{
    const auto target=vlr::TraversalSurface::destination({2.5f,0.f,2.5f},0,1);
    ASSERT_TRUE(target.has_value());
    EXPECT_FLOAT_EQ(target->y,0.5f);
}
