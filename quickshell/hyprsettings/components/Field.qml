import QtQuick
import "../island/theme"

// Single-line text field.
Rectangle {
    id: f
    property alias text: input.text
    property alias input: input
    property string placeholder: ""
    property bool password: false
    property string icon: ""
    signal accepted()
    implicitWidth: 220
    implicitHeight: 30
    radius: 8
    color: Theme.button
    border.color: input.activeFocus ? Theme.accent : Theme.border
    border.width: input.activeFocus ? 1.5 : 1

    Text {
        id: ic
        visible: f.icon !== ""
        x: 9
        anchors.verticalCenter: parent.verticalCenter
        text: f.icon
        color: Theme.textTertiary
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 14
    }
    TextInput {
        id: input
        anchors.left: ic.visible ? ic.right : parent.left
        anchors.leftMargin: ic.visible ? 6 : 10
        anchors.right: parent.right
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.text
        selectionColor: Theme.accent
        selectedTextColor: "white"
        font.family: Theme.fontFamily
        font.pixelSize: 13
        clip: true
        echoMode: f.password ? TextInput.Password : TextInput.Normal
        onAccepted: f.accepted()
        Text {
            visible: input.text === "" && !input.preeditText
            anchors.verticalCenter: parent.verticalCenter
            text: f.placeholder
            color: Theme.textTertiary
            font: input.font
        }
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.IBeamCursor
        acceptedButtons: Qt.NoButton
    }
}
