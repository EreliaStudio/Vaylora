cmake_minimum_required(VERSION 3.25)
project(Vaylora VERSION 0.0.1 LANGUAGES CXX)

include(FetchContent)

set(SPARKLE_BUILD_GRAPHICS ON CACHE BOOL "" FORCE)
set(SPARKLE_BUILD_TESTS OFF CACHE BOOL "" FORCE)
set(SPARKLE_BUILD_TEST_LIBRARY ON CACHE BOOL "" FORCE)

FetchContent_Declare(
    Sparkle
    GIT_REPOSITORY https://github.com/EreliaStudio/Sparkle.git
    # V0.1.5 branch snapshot, pinned for reproducible builds.
    GIT_TAG 558640bd90249c07217761851af009d132eff469
    GIT_SHALLOW FALSE
)
FetchContent_MakeAvailable(Sparkle)

add_executable(Vaylora src/main.cpp)
target_compile_features(Vaylora PRIVATE cxx_std_23)
target_link_libraries(Vaylora PRIVATE sparkle::sparkle)

include(CTest)
if(BUILD_TESTING)
    add_executable(MainMenuGoldenTest tests/main_menu_golden.cpp)
    target_include_directories(MainMenuGoldenTest PRIVATE src)
    target_link_libraries(MainMenuGoldenTest PRIVATE Sparkle::TestLibrary)
    add_test(NAME MainMenuGoldenTest COMMAND MainMenuGoldenTest "${CMAKE_BINARY_DIR}/golden-output" "${CMAKE_CURRENT_SOURCE_DIR}/tests/golden/main_menu.png")
endif()

add_custom_command(TARGET Vaylora POST_BUILD COMMAND ${CMAKE_COMMAND} -E copy_directory "${CMAKE_CURRENT_SOURCE_DIR}/assets" "$<TARGET_FILE_DIR:Vaylora>/assets")
