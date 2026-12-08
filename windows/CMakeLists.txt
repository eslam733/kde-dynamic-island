# Dynamic Island for Windows: a Qt 6 app that runs the shared island QML (../shared/contents/ui)
# with Windows backends. Build with MSVC 2022 and Qt 6.8:
#   cmake -S windows -B build -G Ninja -DCMAKE_BUILD_TYPE=Release && cmake --build build
# The runnable app ends up in build/bin.
cmake_minimum_required(VERSION 3.21)
project(DynamicIsland VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/bin)

find_package(Python3 REQUIRED COMPONENTS Interpreter)
find_package(Qt6 6.5 REQUIRED COMPONENTS Core Gui Widgets Qml Quick QuickControls2 Svg Multimedia Test)
qt_standard_project_setup(REQUIRES 6.5)

set(SHARED ${CMAKE_CURRENT_SOURCE_DIR}/../shared/contents)

# ---------------------------------------------------------------- settings defaults from main.xml
set(DEFAULTS_INC ${CMAKE_BINARY_DIR}/gen/defaults.inc)
add_custom_command(
    OUTPUT ${DEFAULTS_INC}
    COMMAND ${Python3_EXECUTABLE} ${CMAKE_CURRENT_SOURCE_DIR}/../tools/gen-windows-defaults.py
            ${SHARED}/config/main.xml ${DEFAULTS_INC}
    DEPENDS ${SHARED}/config/main.xml ${CMAKE_CURRENT_SOURCE_DIR}/../tools/gen-windows-defaults.py
    COMMENT "Generating settings defaults from main.xml")

# ---------------------------------------------------------------- KDE shims (only what the shared QML uses)
qt_add_library(kirigamishim STATIC)
set_source_files_properties(shims/kirigami/Units.qml PROPERTIES QT_QML_SINGLETON_TYPE TRUE)
set(KIRIGAMI_QML shims/kirigami/Icon.qml shims/kirigami/Units.qml shims/kirigami/Separator.qml
                 shims/kirigami/ShadowedTexture.qml shims/kirigami/FormLayout.qml)
set_source_files_properties(${KIRIGAMI_QML} PROPERTIES QT_QML_SOURCE_VERSIONS "2.0")
# Each file sits next to its module's qmldir, so it sees the module's own C++ types.
foreach(file ${KIRIGAMI_QML})
    get_filename_component(name ${file} NAME)
    set_source_files_properties(${file} PROPERTIES QT_RESOURCE_ALIAS ${name})
endforeach()
qt_add_qml_module(kirigamishim
    URI org.kde.kirigami
    OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/qmlmodules/org/kde/kirigami
    VERSION 2.20
    RESOURCE_PREFIX /qt/qml
    QML_FILES ${KIRIGAMI_QML}
    SOURCES shims/kirigami/KirigamiShim.h shims/kirigami/KirigamiShim.cpp)
target_include_directories(kirigamishim PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/shims/kirigami)
target_link_libraries(kirigamishim PRIVATE Qt6::Quick)

qt_add_library(componentsshim STATIC)
set(COMPONENTS_QML shims/components/Label.qml shims/components/TextField.qml shims/components/ToolButton.qml)
set_source_files_properties(${COMPONENTS_QML} PROPERTIES QT_QML_SOURCE_VERSIONS "3.0")
foreach(file ${COMPONENTS_QML})
    get_filename_component(name ${file} NAME)
    set_source_files_properties(${file} PROPERTIES QT_RESOURCE_ALIAS ${name})
endforeach()
qt_add_qml_module(componentsshim
    URI org.kde.plasma.components
    OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/qmlmodules/org/kde/plasma/components
    VERSION 3.0
    RESOURCE_PREFIX /qt/qml
    QML_FILES ${COMPONENTS_QML})
target_link_libraries(componentsshim PRIVATE Qt6::Quick)

qt_add_library(kqcashim STATIC)
qt_add_qml_module(kqcashim
    URI org.kde.kquickcontrolsaddons
    OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/qmlmodules/org/kde/kquickcontrolsaddons
    VERSION 2.0
    RESOURCE_PREFIX /qt/qml
    SOURCES shims/kqca/QImageItem.h shims/kqca/QImageItem.cpp)
target_include_directories(kqcashim PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/shims/kqca)
target_link_libraries(kqcashim PRIVATE Qt6::Quick)

# ---------------------------------------------------------------- pure logic (also used by the tests)
add_library(islandcore STATIC
    src/MediaState.h src/MediaState.cpp src/ConsentStore.h src/ConsentStore.cpp
    src/PowerState.h src/PowerState.cpp src/FullScreenRule.h src/FullScreenRule.cpp
    src/Settings.h src/Settings.cpp ${DEFAULTS_INC})
target_include_directories(islandcore PUBLIC src ${CMAKE_BINARY_DIR}/gen)
target_link_libraries(islandcore PUBLIC Qt6::Core Qt6::Qml)

# ---------------------------------------------------------------- the app
qt_add_executable(DynamicIsland WIN32
    src/main.cpp
    src/IconProvider.h src/IconProvider.cpp
    src/Shell.h src/Shell.cpp
    src/Media.h src/Media.cpp
    src/Audio.h src/Audio.cpp
    src/Power.h src/Power.cpp
    src/Network.h src/Network.cpp
    src/Bluetooth.h src/Bluetooth.cpp
    src/FullScreen.h src/FullScreen.cpp
    src/SystemInfo.h src/SystemInfo.cpp
    src/HotKey.h src/HotKey.cpp
    src/Autostart.h src/Autostart.cpp
    src/Tray.h src/Tray.cpp
    src/WinUtil.h
    app.rc)
qt_add_qml_module(DynamicIsland
    URI DynamicIsland.Windows
    OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/qmlmodules/DynamicIsland/Windows
    VERSION 1.0
)
target_include_directories(DynamicIsland PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/src)
target_compile_definitions(DynamicIsland PRIVATE APP_VERSION="${PROJECT_VERSION}" UNICODE _UNICODE
                           WIN32_LEAN_AND_MEAN NOMINMAX)
target_compile_options(DynamicIsland PRIVATE /EHsc /bigobj /utf-8)
target_link_libraries(DynamicIsland PRIVATE
    islandcore
    Qt6::Gui Qt6::Widgets Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::Svg Qt6::Multimedia
    kirigamishimplugin componentsshimplugin kqcashimplugin
    windowsapp ole32 oleaut32 user32 shell32 wlanapi wtsapi32 advapi32 dwmapi powrprof)

# The QML that runs from disk: the shared island next to the Windows QML, like the Plasma package.
add_custom_command(TARGET DynamicIsland POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E copy_directory ${SHARED}/ui $<TARGET_FILE_DIR:DynamicIsland>/ui
    COMMAND ${CMAKE_COMMAND} -E copy_directory ${SHARED}/claude $<TARGET_FILE_DIR:DynamicIsland>/claude
    COMMAND ${CMAKE_COMMAND} -E copy_directory ${CMAKE_CURRENT_SOURCE_DIR}/qml $<TARGET_FILE_DIR:DynamicIsland>/qml
    COMMAND ${CMAKE_COMMAND} -E copy_directory ${CMAKE_CURRENT_SOURCE_DIR}/icons $<TARGET_FILE_DIR:DynamicIsland>/icons
    COMMENT "Copying the island QML next to the app")

# ---------------------------------------------------------------- tests (pure logic only)
enable_testing()
foreach(name media audio power fullscreen settings)
    qt_add_executable(tst_${name} tests/tst_${name}.cpp)
    target_link_libraries(tst_${name} PRIVATE islandcore Qt6::Test)
    add_test(NAME tst_${name} COMMAND tst_${name})
endforeach()
