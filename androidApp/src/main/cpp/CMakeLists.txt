cmake_minimum_required(VERSION 3.22.1)
project(tera_image LANGUAGES CXX)

add_library(tera_image SHARED png_converter.cpp)
target_compile_features(tera_image PRIVATE cxx_std_17)
target_compile_options(tera_image PRIVATE -Wall -Wextra -fvisibility=hidden -fno-exceptions -fno-rtti)
target_link_libraries(tera_image PRIVATE jnigraphics)
