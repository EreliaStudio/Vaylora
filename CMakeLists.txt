cmake_minimum_required(VERSION 3.25)
project(Vaylora VERSION 0.0.1 LANGUAGES CXX)

set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded")
find_package(sparkle CONFIG REQUIRED COMPONENTS Core Graphics TestLibrary)
add_subdirectory(sparkle_addon)

add_executable(Vaylora src/main.cpp)
target_compile_features(Vaylora PRIVATE cxx_std_23)
target_link_libraries(Vaylora PRIVATE Sparkle::Addon)

include(CTest)
if(BUILD_TESTING)
    add_executable(MainMenuGoldenTest tests/main_menu_golden.cpp)
    target_include_directories(MainMenuGoldenTest PRIVATE src)
    target_link_libraries(MainMenuGoldenTest PRIVATE Sparkle::TestLibrary)
    add_test(NAME MainMenuGoldenTest COMMAND MainMenuGoldenTest "${CMAKE_BINARY_DIR}/golden-output" "${CMAKE_CURRENT_SOURCE_DIR}/tests/golden/main_menu.png")
endif()

add_custom_command(TARGET Vaylora POST_BUILD COMMAND ${CMAKE_COMMAND} -E copy_directory "${CMAKE_CURRENT_SOURCE_DIR}/assets" "$<TARGET_FILE_DIR:Vaylora>/assets")

add_custom_command(TARGET Vaylora POST_BUILD COMMAND ${CMAKE_COMMAND} -E copy_directory "${CMAKE_CURRENT_SOURCE_DIR}/resources" "$<TARGET_FILE_DIR:Vaylora>/resources")
