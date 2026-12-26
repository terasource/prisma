import QtQuick
import "."
import QtQuick.Controls

Menu {
    padding: 5
    background: Rectangle {
        implicitWidth: 230
        radius: Look.outer(11)
        color: Look.ground
        border.color: "#30ffffff"
        GlassShadow { cornerRadius: parent.radius; floating: true }
    }
}
