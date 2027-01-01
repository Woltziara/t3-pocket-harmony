cmake_minimum_required(VERSION 3.16)
project(DeviceStream LANGUAGES CXX)
add_library(devicestream SHARED DeviceStream.cpp)
target_compile_features(devicestream PRIVATE cxx_std_17)
target_link_libraries(devicestream PRIVATE libace_napi.z.so libnative_window.so
  libnative_media_core.so libnative_media_codecbase.so libnative_media_vdec.so)
