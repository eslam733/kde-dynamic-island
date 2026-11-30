// Clipboard watcher for Plasma 6 (KDE's kquickcontrolsaddons). Loaded by main.qml, so if the
// module is missing only the "Copied" previews are lost.
import QtQuick
import org.kde.kquickcontrolsaddons as KQCA

KQCA.Clipboard {
    id: clipboard
    signal copied(string text, bool isImage)
    property string last: ""
    onContentChanged: {
        const formats = clipboard.formats || [];
        // Password managers mark secrets; never show those.
        if (formats.indexOf("x-kde-passwordManagerHint") !== -1) {
            return;
        }
        const isImage = formats.some(f => f.indexOf("image/") === 0);
        const text = isImage ? "" : String(clipboard.contentFormat("text/plain") || "");
        const key = isImage ? "image:" + formats.join(",") : text;
        if (key === last) {
            return;
        }
        last = key;
        copied(text, isImage);
    }
}
