cmake_minimum_required(VERSION 3.21)
project(caelestia-tv-player LANGUAGES CXX)

# The TV mode video player: libmpv through KDE's MpvQt, drawn into its own
# framebuffer so the overlay animates at the display's rate, not the video's.
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 6.5 REQUIRED COMPONENTS Quick)
find_package(MpvQt REQUIRED)

qt_standard_project_setup(REQUIRES 6.5)

qt_add_executable(caelestia-tv-player main.cpp mpvitem.cpp mpvitem.h bridge.h)
qt_add_qml_module(caelestia-tv-player
    URI TvPlayer
    VERSION 1.0
    QML_FILES Main.qml
    NO_RESOURCE_TARGET_PATH
)
target_link_libraries(caelestia-tv-player PRIVATE Qt6::Quick MpvQt::MpvQt)
