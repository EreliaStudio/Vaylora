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

TEST(NavigationGraph, StoresAndRetrievesNestedCell)
{
	vlr::Navigation::Graph graph;
	const spk::Vector3Int coordinate{1, -1, 2};
	vlr::Navigation::Graph::Cell cell;
	cell.heights[vlr::Navigation::Graph::Cell::Center] = 1.f;
	cell.headroom = 3.f;
	graph.add(coordinate, cell);
	const auto *stored = graph.find(coordinate);
	ASSERT_NE(stored, nullptr);
	EXPECT_EQ(stored->heights, cell.heights);
	EXPECT_FLOAT_EQ(stored->headroom, cell.headroom);
}
