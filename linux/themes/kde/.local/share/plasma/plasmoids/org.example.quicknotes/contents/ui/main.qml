import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.components as PC3
import org.kde.plasma.plasma5support as P5Support
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root
    preferredRepresentation: compactRepresentation
    toolTipMainText: "Quick Notes"
    toolTipSubText: notes.count + " notes"

    // ---- helper bridge -------------------------------------------------
    property var pending: ({})

    P5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (source, data) => {
            const cb = root.pending[source]
            delete root.pending[source]
            disconnectSource(source)
            if (cb) cb(data.stdout.trim(), data["exit code"])
        }
    }

    function helper(args, callback) {
        const cmd = "quicknotes-helper " + args
        pending[cmd] = callback || function () {}
        exec.connectSource(cmd)
    }

    function toHex(text) {
        let out = ""
        const bytes = unescape(encodeURIComponent(text))
        for (let i = 0; i < bytes.length; i++)
            out += bytes.charCodeAt(i).toString(16).padStart(2, "0")
        return out
    }

    // ---- state -----------------------------------------------------------
    ListModel { id: notes }
    ListModel { id: hits }
    property string currentId: ""
    property string noteText: ""    // text of the open note; the editor shows this
    property string noteTitle: ""   // mirrors the "# Title" line
    property bool dirty: false

    // Title = first line with leading "#" removed (matches the Rust helper).
    function titleOf(text) {
        const first = text.split("\n")[0] || ""
        return first.replace(/^\s*#+\s*/, "").trim()
    }

    // Replace or insert the "# Title" line at the top of the note.
    function setTitle(t) {
        const lines = noteText.split("\n")
        if (/^\s*#/.test(lines[0] || "")) lines[0] = "# " + t
        else lines.unshift("# " + t)
        noteText = lines.join("\n")
        noteTitle = t
        dirty = true
        saveTimer.restart()
    }

    function refresh(selectId) {
        helper("list", function (out) {
            notes.clear()
            out.split("\n").forEach(function (line) {
                if (!line) return
                const p = line.split("\t")
                notes.append({ noteId: p[0], modified: Number(p[1]),
                               openTodos: Number(p[2]), doneTodos: Number(p[3]),
                               title: p.slice(4).join("\t") })
            })
            if (selectId) root.openNote(selectId)
            else if (!currentId && notes.count > 0) root.openNote(notes.get(0).noteId)
            else if (notes.count === 0) root.createNote()  // always have a note to type into
        })
    }

    function openNote(id) {
        saveTimer.flush()
        currentId = id
        helper("read " + id, function (out) {
            noteText = out
            noteTitle = titleOf(out)
            dirty = false
        })
    }

    function createNote() {
        saveTimer.flush()
        helper("new", function (id) { refresh(id) })
    }

    function deleteCurrent() {
        if (!currentId) return
        const id = currentId
        currentId = ""
        helper("delete " + id, function () { refresh("") })
    }

    function duplicateCurrent() {
        if (!currentId) return
        saveTimer.flush()
        helper("duplicate " + currentId, function (id) { refresh(id) })
    }

    function toggleLine(lineIndex) {
        saveTimer.flush()
        helper("toggle " + currentId + " " + lineIndex, function () { openNote(currentId) })
    }

    // Cross-note search: rows are "id<TAB>line<TAB>snippet".
    function runSearch(query) {
        hits.clear()
        if (query.trim() === "") return
        helper("search " + toHex(query), function (out) {
            hits.clear()
            out.split("\n").forEach(function (line) {
                if (!line) return
                const p = line.split("\t")
                hits.append({ hitId: p[0], lineNo: Number(p[1]), snippet: p.slice(2).join("\t") })
            })
        })
    }

    // Auto-save: write 800 ms after the last edit.
    Timer {
        id: saveTimer
        interval: 800
        onTriggered: flush()
        function flush() {
            if (!root.dirty || !root.currentId) return
            stop()
            root.dirty = false
            root.helper("write " + root.currentId + " " + root.toHex(root.noteText), function () {
                root.refresh("")
            })
        }
    }

    Component.onCompleted: refresh("")

    // ---- compact (panel) view ---------------------------------------------
    compactRepresentation: MouseArea {
        Layout.minimumWidth: Kirigami.Units.iconSizes.medium
        Layout.minimumHeight: Kirigami.Units.iconSizes.medium
        hoverEnabled: true
        onClicked: root.expanded = !root.expanded

        Kirigami.Icon {
            anchors.fill: parent
            source: "accessories-text-editor"
            active: containsMouse
        }
        QQC2.Label {
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            visible: notes.count > 0
            text: notes.count
            font.pixelSize: Kirigami.Units.gridUnit * 0.7
            font.bold: true
        }
    }

    // ---- full (popup) view: two panes -----------------------------------
    fullRepresentation: RowLayout {
        Layout.minimumWidth: Kirigami.Units.gridUnit * 36
        Layout.minimumHeight: Kirigami.Units.gridUnit * 26
        spacing: Kirigami.Units.largeSpacing

        // Left pane: search and note list
        ColumnLayout {
            Layout.preferredWidth: Kirigami.Units.gridUnit * 11
            Layout.fillHeight: true
            spacing: Kirigami.Units.smallSpacing

            PC3.Button {
                Layout.fillWidth: true
                icon.name: "list-add"
                text: "New note"
                onClicked: root.createNote()
            }

            PC3.TextField {
                Layout.fillWidth: true
                placeholderText: "Search all notes…"
                onTextChanged: root.runSearch(text)
            }

            // Search hits take over the list while a query is typed.
            QQC2.ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true

                ListView {
                    clip: true
                    model: hits.count > 0 ? hits : notes
                    delegate: QQC2.ItemDelegate {
                        required property string noteId
                        required property string title
                        required property int openTodos
                        required property string hitId
                        required property string snippet
                        width: ListView.view.width
                        highlighted: (hitId || noteId) === root.currentId
                        text: hitId !== undefined ? snippet : (title + (openTodos > 0 ? "  (" + openTodos + " open)" : ""))
                        onClicked: root.openNote(hitId !== undefined ? hitId : noteId)
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                PC3.ToolButton {
                    icon.name: "edit-copy"
                    enabled: root.currentId !== ""
                    onClicked: root.duplicateCurrent()
                    PC3.ToolTip { text: "Duplicate note" }
                }
                PC3.ToolButton {
                    icon.name: "edit-delete"
                    enabled: root.currentId !== ""
                    onClicked: root.deleteCurrent()
                    PC3.ToolTip { text: "Delete note" }
                }
                Item { Layout.fillWidth: true }
            }
        }

        // Right pane: title, editor, to-dos, status
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Kirigami.Units.smallSpacing

            PC3.TextField {
                Layout.fillWidth: true
                enabled: root.currentId !== ""
                placeholderText: "Note title"
                font.bold: true
                font.pointSize: Kirigami.Theme.defaultFont.pointSize * 1.2
                text: root.noteTitle
                onTextEdited: root.setTitle(text)
            }

            QQC2.ScrollView {
                Layout.fillWidth: true
                Layout.fillHeight: true

                QQC2.TextArea {
                    id: editor
                    font.family: "monospace"
                    wrapMode: TextEdit.Wrap
                    placeholderText: "Write your note here.\nUse '- [ ] task' for to-dos."
                    text: root.noteText
                    // onTextEdited fires only for user typing, which avoids feedback loops.
                    onTextEdited: {
                        root.noteText = text
                        root.noteTitle = root.titleOf(text)
                        root.dirty = true
                        saveTimer.restart()
                    }
                }
            }

            // To-dos: click a checkbox to toggle it in the file.
            ColumnLayout {
                Layout.fillWidth: true
                visible: todoRepeater.count > 0
                spacing: 0
                Repeater {
                    id: todoRepeater
                    model: root.noteText.split("\n").map(function (l, i) {
                        return { line: l, index: i }
                    }).filter(function (o) {
                        return /^\s*- \[[ xX]\]/.test(o.line)
                    })
                    delegate: PC3.CheckBox {
                        required property var modelData
                        Layout.fillWidth: true
                        text: modelData.line.replace(/^\s*- \[[ xX]\]\s*/, "")
                        checked: /\[[xX]\]/.test(modelData.line)
                        onClicked: root.toggleLine(modelData.index)
                    }
                }
            }

            PC3.Label {
                Layout.fillWidth: true
                opacity: 0.7
                text: {
                    const t = root.noteText.trim()
                    const words = t === "" ? 0 : t.split(/\s+/).length
                    const todos = (root.noteText.match(/^\s*- \[[ xX]\]/gm) || []).length
                    const state = root.dirty ? "Saving…" : (root.currentId ? "Saved" : "No note selected")
                    return state + "  ·  " + words + " words  ·  " + todos + " to-dos"
                }
            }
        }
    }
}
