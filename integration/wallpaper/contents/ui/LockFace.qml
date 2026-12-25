import QtQuick

// The clock of the lock screen. The password field and everything about unlocking stay KDE's own.
Item {
    id: face
    property string weather: ""
    property bool english: false
    readonly property var place: Qt.locale(english ? "en_US" : "tr_TR")
    property date now: new Date()
    readonly property real unit: Math.max(0.6, height / 1080)
    Timer { interval: 1000; repeat: true; running: true; onTriggered: face.now = new Date() }
    Rectangle {
        width: parent.width; height: parent.height * 0.6
        gradient: Gradient {
            GradientStop { position: 0; color: "#66000000" }
            GradientStop { position: 1; color: "#00000000" }
        }
    }
    Column {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.1
        spacing: 2 * face.unit
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: [face.place.toString(face.now, "d MMMM dddd"), face.weather].filter(Boolean).join("   ·   ")
            color: "#e6ffffff"
            font { family: "Inter Variable"; pixelSize: 24 * face.unit; weight: Font.DemiBold }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: Qt.formatTime(face.now, "HH:mm")
            color: "#ffffff"
            font { family: "Inter Variable"; pixelSize: 168 * face.unit; weight: Font.Bold; letterSpacing: -5 * face.unit; features: ({ "tnum": 1 }) }
        }
    }
    Loader {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: parent.height * 0.09 }
        source: "LockSong.qml"
        onLoaded: item.unit = Qt.binding(() => face.unit)
    }
}
