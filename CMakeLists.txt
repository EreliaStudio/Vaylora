cmake_minimum_required(VERSION 3.25)
project(Vaylora VERSION 0.0.1 LANGUAGES CXX)

set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded")
find_package(sparkle CONFIG REQUIRED COMPONENTS Core Graphics TestLibrary)
add_subdirectory(sparkle_addon)

add_executable(Vaylora src/main.cpp)
target_compile_features(Vaylora PRIVATE cxx_std_23)
target_link_libraries(Vaylora PRIVATE Sparkle::Addon)

function(copy_runtime_resources target)
    add_custom_target(${target}Resources
        COMMAND ${CMAKE_COMMAND} -E copy_directory "${CMAKE_CURRENT_SOURCE_DIR}/assets" "$<TARGET_FILE_DIR:${target}>/assets"
        COMMAND ${CMAKE_COMMAND} -E copy_directory "${CMAKE_CURRENT_SOURCE_DIR}/resources" "$<TARGET_FILE_DIR:${target}>/resources"
        VERBATIM)
    add_dependencies(${target} ${target}Resources)
endfunction()

copy_runtime_resources(Vaylora)

include(CTest)
if(BUILD_TESTING)
    add_executable(WorldGoldenTest tests/world_golden.cpp)
    target_include_directories(WorldGoldenTest PRIVATE src)
    target_link_libraries(WorldGoldenTest PRIVATE Sparkle::TestLibrary Sparkle::Addon)
    target_compile_features(WorldGoldenTest PRIVATE cxx_std_23)
    copy_runtime_resources(WorldGoldenTest)
    add_custom_target(GameplayCaptures
        DEPENDS WorldGoldenTest
        VERBATIM)
    foreach(scenario VoxelCube VoxelSlope VoxelSlab VoxelStair RoomOverview RoomTravelling ThirdPersonTraversal)
        add_custom_command(TARGET GameplayCaptures POST_BUILD
            COMMAND $<TARGET_FILE:WorldGoldenTest> "${CMAKE_BINARY_DIR}/gameplay-captures" ${scenario}
            WORKING_DIRECTORY "$<TARGET_FILE_DIR:WorldGoldenTest>"
            VERBATIM)
    endforeach()
endif()


