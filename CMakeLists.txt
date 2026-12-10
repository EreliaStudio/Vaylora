cmake_minimum_required(VERSION 3.25)
project(Vaylora VERSION 0.0.1 LANGUAGES CXX)

set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded")
find_package(sparkle CONFIG REQUIRED COMPONENTS Core Graphics TestLibrary)
add_subdirectory(sparkle_addon)

add_executable(Vaylora src/main.cpp)
target_compile_features(Vaylora PRIVATE cxx_std_23)
target_link_libraries(Vaylora PRIVATE Sparkle::Addon)
target_compile_definitions(Vaylora PRIVATE $<$<CONFIG:Debug>:VLR_ENABLE_MACROS>)
target_sources(Vaylora PRIVATE $<$<CONFIG:Debug>:${CMAKE_CURRENT_SOURCE_DIR}/src/debug/macro_runner.cpp>)
target_link_libraries(Vaylora PRIVATE $<$<CONFIG:Debug>:Sparkle::TestLibrary>)

function(copy_runtime_resources target)
    add_custom_target(${target}Resources
        COMMAND ${CMAKE_COMMAND} -E copy_directory "${CMAKE_CURRENT_SOURCE_DIR}/assets" "$<TARGET_FILE_DIR:${target}>/assets"
        COMMAND ${CMAKE_COMMAND} -E copy_directory "${CMAKE_CURRENT_SOURCE_DIR}/resources" "$<TARGET_FILE_DIR:${target}>/resources"
        VERBATIM)
    add_dependencies(${target} ${target}Resources)
endfunction()

copy_runtime_resources(Vaylora)

include(CTest)
