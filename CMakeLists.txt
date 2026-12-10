cmake_minimum_required(VERSION 3.25)
project(Vaylora VERSION 0.0.1 LANGUAGES CXX)

set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded")
find_package(sparkle 0.1.5 EXACT CONFIG REQUIRED COMPONENTS Core Graphics TestLibrary)
add_subdirectory(sparkle_addon)

add_executable(Vaylora
    src/main.cpp
    src/game_widget.cpp
    src/menu/menu_page.cpp
    src/menu/home_page.cpp
    src/menu/new_game_page.cpp
    src/menu/continue_game_page.cpp
    src/menu/settings_page.cpp
    src/menu/main_menu.cpp
    src/save/save_repository.cpp
    src/movement/system.cpp
    src/world_scene.cpp
    src/world_widget.cpp
)
target_compile_features(Vaylora PRIVATE cxx_std_23)
target_include_directories(Vaylora PRIVATE src)
target_link_libraries(Vaylora PRIVATE Sparkle::Addon)
target_compile_definitions(Vaylora PRIVATE $<$<CONFIG:Debug>:VLR_ENABLE_MACROS>)
target_sources(Vaylora PRIVATE
    $<$<CONFIG:Debug>:${CMAKE_CURRENT_SOURCE_DIR}/src/debug/macro_runner.cpp>
    $<$<CONFIG:Debug>:${CMAKE_CURRENT_SOURCE_DIR}/src/debug/macro_runtime.cpp>
    $<$<CONFIG:Debug>:${CMAKE_CURRENT_SOURCE_DIR}/src/debug/console_widget.cpp>
    $<$<CONFIG:Debug>:${CMAKE_CURRENT_SOURCE_DIR}/src/debug/widget_input.cpp>
)
target_link_libraries(Vaylora PRIVATE $<$<CONFIG:Debug>:Sparkle::TestLibrary>)

function(copy_runtime_resources target)
    add_custom_target(${target}Resources
        COMMAND ${CMAKE_COMMAND} -E copy_directory "${CMAKE_CURRENT_SOURCE_DIR}/assets" "$<TARGET_FILE_DIR:${target}>/assets"
        COMMAND ${CMAKE_COMMAND} -E copy_directory "${CMAKE_CURRENT_SOURCE_DIR}/resources" "$<TARGET_FILE_DIR:${target}>/resources"
        VERBATIM)
    add_dependencies(${target} ${target}Resources)
endfunction()

copy_runtime_resources(Vaylora)
add_custom_command(TARGET Vaylora POST_BUILD
    COMMAND ${CMAKE_COMMAND} -Dconfig=$<CONFIG> -Dsource=${CMAKE_CURRENT_SOURCE_DIR}/macros -Ddestination=$<TARGET_FILE_DIR:Vaylora>/macros -P ${CMAKE_CURRENT_SOURCE_DIR}/tools/copy_debug_macros.cmake
    VERBATIM
)

include(CTest)
if(BUILD_TESTING)
    find_package(GTest CONFIG REQUIRED)
    add_executable(VayloraUnitTests
        tests/world_test.cpp
        tests/save_repository_test.cpp
        tests/macro_event_release_test.cpp
        src/save/save_repository.cpp
        src/movement/system.cpp
        tests/navigation_graph_test.cpp
    )
    target_include_directories(VayloraUnitTests PRIVATE src)
    target_compile_features(VayloraUnitTests PRIVATE cxx_std_23)
    target_link_libraries(VayloraUnitTests PRIVATE GTest::gtest_main Sparkle::Addon)
    target_compile_definitions(VayloraUnitTests PRIVATE VLR_TEST_ASSETS="${CMAKE_CURRENT_SOURCE_DIR}/assets")
    include(GoogleTest)
    gtest_discover_tests(VayloraUnitTests)

    add_executable(VayloraMacroUnitTests tests/macro_runtime_test.cpp src/debug/macro_runtime.cpp)
    target_include_directories(VayloraMacroUnitTests PRIVATE src)
    target_compile_features(VayloraMacroUnitTests PRIVATE cxx_std_23)
    target_compile_definitions(VayloraMacroUnitTests PRIVATE VLR_ENABLE_MACROS)
    target_link_libraries(VayloraMacroUnitTests PRIVATE GTest::gtest_main Sparkle::Addon)
    gtest_discover_tests(VayloraMacroUnitTests)
endif()
