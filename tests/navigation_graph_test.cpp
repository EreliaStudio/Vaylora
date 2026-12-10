#include "navigation/graph.hpp"
#include <gtest/gtest.h>

TEST(NavigationGraph, NewGraphIsEmpty)
{
	vlr::Navigation::Graph graph;
	EXPECT_TRUE(graph.empty());
	EXPECT_EQ(graph.size(), 0u);
	graph.clear();
	EXPECT_TRUE(graph.empty());
}
