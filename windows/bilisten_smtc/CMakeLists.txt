cmake_minimum_required(VERSION 3.14)
project(bilisten_smtc LANGUAGES CXX)

# 阶段 9B：Windows SMTC 自研 C++/WinRT DLL（零第三方 pub 插件，不改动任何插件缓存源码）。
# 注意：不能调用模板自带的 apply_standard_settings()——它定义了 _HAS_EXCEPTIONS=0，
# 而 C++/WinRT（winrt::hresult_error / check_hresult）依赖标准 C++ 异常机制。

# 定位 Windows 10 SDK 根目录与包含 C++/WinRT 头的最新版本号。
if(DEFINED ENV{WindowsSdkDir} AND NOT "$ENV{WindowsSdkDir}" STREQUAL "")
  set(_BIS_SDK_ROOT_RAW "$ENV{WindowsSdkDir}")
else()
  get_filename_component(_BIS_SDK_ROOT_RAW
    "[HKEY_LOCAL_MACHINE\\SOFTWARE\\Microsoft\\Windows Kits\\Installed Roots;KitsRoot10]"
    ABSOLUTE)
endif()
file(TO_CMAKE_PATH "${_BIS_SDK_ROOT_RAW}" _BIS_SDK_ROOT_NORM)
# 去掉尾部多余的正斜杠，后续一律用 "${_BIS_SDK_ROOT}/Include/..." 拼接，避免少斜杠或反斜杠转义。
string(REGEX REPLACE "/+$" "" _BIS_SDK_ROOT "${_BIS_SDK_ROOT_NORM}")

set(_BIS_SDK_VER "")
if(DEFINED CMAKE_VS_WINDOWS_SDK_VERSION
   AND EXISTS "${_BIS_SDK_ROOT}/Include/${CMAKE_VS_WINDOWS_SDK_VERSION}/cppwinrt/winrt/Windows.Media.h")
  set(_BIS_SDK_VER "${CMAKE_VS_WINDOWS_SDK_VERSION}")
else()
  file(GLOB _BIS_SDK_DIRS LIST_DIRECTORIES true "${_BIS_SDK_ROOT}/Include/*")
  foreach(_dir IN LISTS _BIS_SDK_DIRS)
    if(EXISTS "${_dir}/cppwinrt/winrt/Windows.Media.h")
      get_filename_component(_name "${_dir}" NAME)
      if(_BIS_SDK_VER STREQUAL "" OR "${_name}" VERSION_GREATER "${_BIS_SDK_VER}")
        set(_BIS_SDK_VER "${_name}")
      endif()
    endif()
  endforeach()
endif()

if(_BIS_SDK_VER STREQUAL "")
  message(FATAL_ERROR "bilisten_smtc: 未找到含 C++/WinRT 头文件的 Windows 10 SDK 版本")
endif()

if(CMAKE_SIZEOF_VOID_P EQUAL 8)
  set(_BIS_SDK_ARCH "x64")
else()
  set(_BIS_SDK_ARCH "x86")
endif()

set(_BIS_UM_LIB_DIR "${_BIS_SDK_ROOT}/Lib/${_BIS_SDK_VER}/um/${_BIS_SDK_ARCH}")

add_library(bilisten_smtc SHARED "bilisten_smtc.cpp")

target_include_directories(bilisten_smtc PRIVATE
  "${_BIS_SDK_ROOT}/Include/${_BIS_SDK_VER}/cppwinrt")

target_compile_features(bilisten_smtc PRIVATE cxx_std_20)
# 显式启用标准 C++ 异常（/EHsc 与 _HAS_EXCEPTIONS=1），与宿主 runner 隔离在独立 DLL 内互不干扰。
target_compile_options(bilisten_smtc PRIVATE /EHsc /W3 /utf-8 /bigobj)
target_compile_definitions(bilisten_smtc PRIVATE
  "_HAS_EXCEPTIONS=1"
  "NOMINMAX"
  "WIN32_LEAN_AND_MEAN"
  "UNICODE"
  "_UNICODE")

set(_BIS_LINK_LIBS "${_BIS_UM_LIB_DIR}/WindowsApp.lib" "ole32")
if(EXISTS "${_BIS_UM_LIB_DIR}/runtimeobject.lib")
  list(APPEND _BIS_LINK_LIBS "${_BIS_UM_LIB_DIR}/runtimeobject.lib")
endif()
target_link_libraries(bilisten_smtc PRIVATE ${_BIS_LINK_LIBS})
