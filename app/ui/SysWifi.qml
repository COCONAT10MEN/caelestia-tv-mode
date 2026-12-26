import QtQuick
import qs.services

SysPage {
    id: root

    name: "wifi"
    title: qsTr("Wi-Fi")
    status: wifi.status
    wrong: wifi.error !== ""
    instead: wifi

    WifiPanel {
        id: wifi

        x: 60
        y: 144
        width: root.panelWidth - 120
        height: root.panelHeight - y - 24
        page: root
        base: root.base
        manage: true
    }
}
