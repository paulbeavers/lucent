// A card in the system overview: an icon and a title, a figure at the right with
// an optional note after it, and the content below.

import QtQuick
import QtQuick.Layouts

Rectangle {
    id: section

    default property alias content: inner.data
    property string title: ""
    property string icon: ""
    property color accent: Theme.c("blue")
    property string figure: ""
    property string note: ""
    property color noteColor: accent

    radius: 12
    color: Theme.alpha("mantle", 0.9)
    border.width: 1
    border.color: Theme.c("surface0")
    implicitHeight: head.height + inner.implicitHeight + 34

    RowLayout {
        id: head
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }

        Label { text: section.icon; color: section.accent; font.pixelSize: 18 }
        Label { text: section.title; font.pixelSize: 16; font.bold: true }
        // Cut short rather than spilling out of a narrow card.
        Label {
            text: section.figure
            color: section.accent
            font.pixelSize: 16
            font.bold: true
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideLeft
        }
        Label {
            visible: section.note !== ""
            text: section.note
            color: section.noteColor
            font.pixelSize: 16
            font.bold: true
            Layout.leftMargin: 6
        }
    }

    ColumnLayout {
        id: inner
        anchors { left: parent.left; right: parent.right; top: head.bottom; bottom: parent.bottom
                  margins: 14; topMargin: 10 }
        spacing: 8
    }
}
