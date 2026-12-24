import QtQuick
import QtQuick.Controls

Menu {
    padding: 5
    background: Rectangle {
        implicitWidth: 230
        radius: 11
        color: "#fa202028"
        border.color: "#30ffffff"
        GlassShadow { cornerRadius: parent.radius; floating: true }
    }
}
