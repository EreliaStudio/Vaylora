if(config STREQUAL "Debug")
    file(COPY "${source}/" DESTINATION "${destination}")
endif()
