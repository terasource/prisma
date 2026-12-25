import QtQuick
import org.kde.plasma.private.mpris as Mpris

Rectangle {
    id: song
    property real unit: 1
    readonly property var player: players.currentPlayer
    visible: !!player && !!player.track
    width: 420 * unit; height: 92 * unit
    radius: 26 * unit
    color: "#8c000000"
    Mpris.Mpris2Model { id: players }
    Row {
        anchors { fill: parent; margins: 14 * song.unit }
        spacing: 16 * song.unit
        Image {
            id: cover
            width: height; height: parent.height
            visible: status === Image.Ready
            source: song.player?.artUrl ?? ""
            sourceSize: Qt.size(160, 160)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - (cover.visible ? cover.width + parent.spacing : 0)
            spacing: 4 * song.unit
            Text { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: song.player?.track ?? ""; color: "#ffffff"; font { family: "Inter Variable"; pixelSize: 19 * song.unit; weight: Font.Bold } }
            Text { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: song.player?.artist ?? ""; color: "#c8ffffff"; font { family: "Inter Variable"; pixelSize: 16 * song.unit } }
        }
    }
}
