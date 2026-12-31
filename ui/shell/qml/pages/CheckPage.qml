import QtQuick
import PiDeck

// Finds out what is wrong with the deck: rules that look at its readings and
// logs, and a test that goes through everything once. None of it is an AI, those
// have an area of their own.
Item {
    id: page

    // Set by the host while this page is the open one.
    property bool shown: false
    signal openRequested(string id)
    signal confirmRequested(string title, string text, string action, var callback)
    signal offerRequested(string title, string text, string action, var callback)
    signal toldRequested(string text)
    signal noticeRequested(string text)
    signal examRequested(string kind, var question, var callback)
    signal padRequested(bool shown)

    /// `findings` or `selftest`.
    property string part: "findings"
    readonly property bool testing: part === "selftest"
    readonly property alias hiddenOnes: list.hiddenOnes
    readonly property alias answers: test.answers
    readonly property alias working: test.working
    readonly property alias finished: test.finished
    readonly property var hints: testing ? test.hints : list.hints
    readonly property string note: testing ? test.note : list.note
    readonly property Item entry: testing ? test.entry : list.entry

    Segmented {
        id: parts
        objectName: "parts"
        anchors { right: parent.right; rightMargin: Theme.margin + Theme.aside + 10 }
        y: 4
        padding: 18
        floating: true
        options: [
            { value: "findings", label: Daemon.findings.length > 0 ? qsTr("Findings (%1)").arg(Daemon.findings.length) : qsTr("Findings") },
            { value: "selftest", label: qsTr("Self test") }
        ]
        current: page.part
        onPicked: value => page.part = value
    }
    Findings {
        id: list
        anchors { fill: parent; topMargin: Theme.top; bottomMargin: Theme.bottom; leftMargin: Theme.margin; rightMargin: Theme.margin }
        visible: !page.testing
        shown: page.shown && !page.testing
        onConfirmRequested: (title, text, action, callback) => page.confirmRequested(title, text, action, callback)
        onOfferRequested: (title, text, action, callback) => page.offerRequested(title, text, action, callback)
    }
    SelfTest {
        id: test
        objectName: "selfTest"
        anchors { fill: parent; topMargin: Theme.top; bottomMargin: Theme.bottom; leftMargin: Theme.margin; rightMargin: Theme.margin }
        visible: page.testing
        shown: page.shown && page.testing
        onOpenRequested: id => page.openRequested(id)
        onToldRequested: text => page.toldRequested(text)
        onNoticeRequested: text => page.noticeRequested(text)
        onExamRequested: (kind, question, callback) => page.examRequested(kind, question, callback)
        onPadRequested: shown => page.padRequested(shown)
    }
}
