cmake_minimum_required(VERSION 3.14)
project(bilisten_lyrics LANGUAGES CXX)

# 二期 9C：Windows 桌面悬浮歌词自研 Win32 + GDI+ 原生 DLL（零第三方插件、不新开线程/进程）。
# 窗口在 Flutter 主 UI 线程创建并复用宿主消息泵，随主进程退出销毁，绝无孤儿进程/幽灵窗口。

add_library(bilisten_lyrics SHARED "bilisten_lyrics.cpp")

target_compile_features(bilisten_lyrics PRIVATE cxx_std_20)
target_compile_options(bilisten_lyrics PRIVATE /EHsc /W3 /utf-8)
target_compile_definitions(bilisten_lyrics PRIVATE
  "NOMINMAX"
  "UNICODE"
  "_UNICODE"
  "_HAS_EXCEPTIONS=1")

target_link_libraries(bilisten_lyrics PRIVATE
  "user32"
  "gdi32"
  "gdiplus"
  "msimg32"
  "ole32")
