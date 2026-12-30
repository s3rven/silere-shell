import QtQuick

// a part most rows never show, built when it is first wanted. It stays from then on, so it can leave with its fade and
// hand on the keyboard's focus
Loader {
    id: root

    property bool wanted: false
    property bool _kept: false
    active: root.wanted || root._kept
    onLoaded: root._kept = true
}
