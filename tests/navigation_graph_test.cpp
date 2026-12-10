#include <gtest/gtest.h>
#include "navigation/navigation_graph.hpp"

TEST(NavigationGraph, NewGraphIsEmpty)
{
    vlr::NavigationGraph graph;
    EXPECT_TRUE(graph.empty());
    EXPECT_EQ(graph.size(),0u);
    graph.clear();
    EXPECT_TRUE(graph.empty());
}
