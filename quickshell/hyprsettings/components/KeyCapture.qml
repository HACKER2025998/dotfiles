import QtQuick
import "../island/theme"
import "../i18n"

// Click, then press a key combination: `combo` becomes e.g. "SUPER + SHIFT + U".
// Combos already taken by Hyprland never reach the window, so they can't be captured
// (type them in the text field instead).
Rectangle {
    id: cap
    property string combo: ""
    property bool listening: activeFocus
    implicitWidth: 240
    implicitHeight: 30
    radius: 8
    color: listening ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.15) : Theme.button
    border.color: listening ? Theme.accent : Theme.border
    activeFocusOnTab: true

    readonly property var names: ({
        [Qt.Key_Return]: "Return", [Qt.Key_Enter]: "Return", [Qt.Key_Space]: "SPACE", [Qt.Key_Tab]: "Tab",
        [Qt.Key_Backspace]: "BackSpace", [Qt.Key_Delete]: "Delete", [Qt.Key_Insert]: "Insert", [Qt.Key_Home]: "Home",
        [Qt.Key_End]: "End", [Qt.Key_PageUp]: "Prior", [Qt.Key_PageDown]: "Next", [Qt.Key_Left]: "left",
        [Qt.Key_Right]: "right", [Qt.Key_Up]: "up", [Qt.Key_Down]: "down", [Qt.Key_Print]: "Print",
        [Qt.Key_Comma]: "comma", [Qt.Key_Semicolon]: "semicolon", [Qt.Key_Period]: "period", [Qt.Key_Slash]: "slash",
        [Qt.Key_Colon]: "colon", [Qt.Key_Exclam]: "exclam", [Qt.Key_Minus]: "minus", [Qt.Key_Equal]: "equal",
        [Qt.Key_Plus]: "plus", [Qt.Key_Asterisk]: "asterisk", [Qt.Key_Dollar]: "dollar",
        [Qt.Key_Ampersand]: "ampersand", [Qt.Key_ParenLeft]: "parenleft", [Qt.Key_ParenRight]: "parenright",
        [Qt.Key_Underscore]: "underscore", [Qt.Key_Apostrophe]: "apostrophe", [Qt.Key_QuoteDbl]: "quotedbl",
        [Qt.Key_Less]: "less", [Qt.Key_Greater]: "greater", [Qt.Key_Escape]: "Escape"
    })
    function keyName(e) {
        if (e.key >= Qt.Key_A && e.key <= Qt.Key_Z) return String.fromCharCode(e.key)
        if (e.key >= Qt.Key_0 && e.key <= Qt.Key_9) return String.fromCharCode(e.key)
        if (e.key >= Qt.Key_F1 && e.key <= Qt.Key_F35) return "F" + (e.key - Qt.Key_F1 + 1)
        if (names[e.key]) return names[e.key]
        if (e.text && e.text.length === 1) return e.text
        return ""
    }

    Keys.onPressed: e => {
        e.accepted = true
        if ([Qt.Key_Shift, Qt.Key_Control, Qt.Key_Alt, Qt.Key_Meta, Qt.Key_Super_L, Qt.Key_Super_R, Qt.Key_AltGr].includes(e.key)) return
        if (e.key === Qt.Key_Escape && e.modifiers === Qt.NoModifier) { cap.focus = false; return }
        const k = keyName(e)
        if (!k) return
        const mods = []
        if (e.modifiers & Qt.MetaModifier) mods.push("SUPER")
        if (e.modifiers & Qt.ControlModifier) mods.push("CTRL")
        if (e.modifiers & Qt.AltModifier) mods.push("ALT")
        if (e.modifiers & Qt.ShiftModifier) mods.push("SHIFT")
        cap.combo = mods.concat([k]).join(" + ")
        cap.focus = false
    }

    Text {
        anchors.centerIn: parent
        width: parent.width - 16
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: cap.listening ? Lang.tr("Press the keys…  (Esc: cancel)") : cap.combo !== "" ? cap.combo : Lang.tr("Click to record")
        color: cap.listening ? Theme.accent : cap.combo !== "" ? Theme.text : Theme.textTertiary
        font.family: Theme.fontFamily
        font.pixelSize: 12
        font.weight: cap.combo !== "" && !cap.listening ? Font.DemiBold : Font.Normal
    }
    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: cap.forceActiveFocus() }
}
