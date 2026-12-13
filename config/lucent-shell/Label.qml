// Text as everything in the shell draws it. Plain, because window titles and
// process names come from other programs: as rich text, a title could fetch an
// image or imitate the menu around it.

import QtQuick

Text {
    textFormat: Text.PlainText
    color: Theme.c("text")
    font.family: Theme.font
}
