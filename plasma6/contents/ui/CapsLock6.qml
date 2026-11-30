// Caps Lock state on Plasma 6 (the keyboard indicator's module). main.qml loads this with a
// Loader, so if the module is missing only Caps Lock alerts are lost.
import QtQuick
import org.kde.plasma.private.keyboardindicator as KeyboardIndicator

KeyboardIndicator.KeyState {
    key: Qt.Key_CapsLock
}
