# A harness around the Omasheet app's own Character::derive, for fuzz.py.
# OMASHEET is the app's checkout, built (cmake -B build) so that
# build/libomasheet_core.a exists.
cmake_minimum_required(VERSION 3.21)
project(derive CXX)
set(CMAKE_CXX_STANDARD 17)
set(CMAKE_AUTORCC ON)
find_package(Qt6 REQUIRED COMPONENTS Core Gui Network Qml Quick QuickControls2 Svg DBus)
configure_file(${OMASHEET}/src/rules.json ${CMAKE_BINARY_DIR}/rules.json COPYONLY)
file(WRITE ${CMAKE_BINARY_DIR}/rules.qrc "<RCC><qresource prefix=\"/\"><file>rules.json</file></qresource></RCC>\n")
add_executable(derive main.cpp ${CMAKE_BINARY_DIR}/rules.qrc)
target_include_directories(derive PRIVATE ${OMASHEET}/src)
target_link_libraries(derive PRIVATE ${OMASHEET}/build/libomasheet_core.a Qt6::Core Qt6::Gui Qt6::Network Qt6::Qml
                      Qt6::Quick Qt6::QuickControls2 Qt6::Svg Qt6::DBus)
