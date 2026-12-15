// Kirigami.Icon: an icon by freedesktop name (from the bundled Breeze icons, through the app's
// image://icon provider) or a picture by URL. With isMask, the icon is drawn in `color`.
import QtQuick

Item {
    id: icon
    property var source: ""
    property color color: "transparent"
    property bool isMask: false
    property string fallback: "application-x-executable"
    property bool active: false
    property bool smooth: true
    readonly property bool valid: image.status === Image.Ready
    implicitWidth: 22
    implicitHeight: 22

    readonly property string sourceText: source === undefined || source === null ? "" : String(source)
    readonly property bool isUrl: /^[a-z]+:/i.test(sourceText) && !/^image:\/\/icon\//.test(sourceText)
        || sourceText.charAt(0) === "/"
    readonly property bool tinted: isMask
    // Kirigami draws a mask icon in the text colour (white on the island) unless a colour is set.
    readonly property color tint: icon.color.a > 0 ? icon.color : "#ffffff"

    Image {
        id: image
        anchors.fill: parent
        fillMode: Image.PreserveAspectFit
        asynchronous: icon.isUrl
        smooth: icon.smooth
        mipmap: true
        sourceSize.width: Math.max(16, Math.ceil(icon.width * 2))
        sourceSize.height: Math.max(16, Math.ceil(icon.height * 2))
        source: {
            const text = icon.sourceText;
            if (!text) {
                return "";
            }
            if (icon.isUrl) {
                return text;
            }
            const name = text.replace(/^image:\/\/icon\//, "");
            return "image://icon/" + encodeURIComponent(name)
                + (icon.tinted ? "?color=" + encodeURIComponent(icon.tint.toString()) : "");
        }
    }
}
