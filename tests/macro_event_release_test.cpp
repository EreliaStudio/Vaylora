#include "services/macro_event_service.hpp"
#include <gtest/gtest.h>

#ifdef VLR_ENABLE_MACROS
#	error The normal game unit tests must not enable macro instrumentation
#endif

TEST(MacroEventRelease, DoesNotEvaluateEventArguments)
{
	int evaluations = 0;
	VLR_MACRO_EVENT((++evaluations, "release.instrumentation.sentinel"));
	EXPECT_EQ(evaluations, 0);
}
