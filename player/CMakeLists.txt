cmake_minimum_required(VERSION 3.21)
project(caelestia-tv-mpv LANGUAGES CXX)

# The TV mode video: libmpv through KDE's MpvQt, as a QML module (TvMpv) that TV mode
# loads in its own window. Drawn into its own framebuffer, so the overlay animates at
# the display's rate, not the video's.
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.5 REQUIRED COMPONENTS Quick)
find_package(MpvQt REQUIRED)

qt_standard_project_setup(REQUIRES 6.5)

qt_add_qml_module(tvmpv
    URI TvMpv
    VERSION 1.0
    PLUGIN_TARGET tvmpv
    OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/qml/TvMpv
    SOURCES mpvitem.cpp mpvitem.h drawnby.cpp drawnby.h
)
target_link_libraries(tvmpv PRIVATE Qt6::Quick MpvQt::MpvQt)
