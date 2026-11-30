// Night light on Plasma 6.2+ (the brightness widget's module). main.qml loads this with a Loader,
// so if the module is missing only the night-light toggle disappears.
import QtQuick
import org.kde.plasma.private.brightnesscontrolplugin

NightLightControl {}
