import QtQuick
import "."
import QtQuick.Controls

Menu {
    padding: Look.unit
    background: Rectangle {
        implicitWidth: 230
        radius: Look.controlRadius
        color: Look.ground
        border.color: Look.hairline
        GlassShadow { cornerRadius: parent.radius; floating: true }
    }
}
