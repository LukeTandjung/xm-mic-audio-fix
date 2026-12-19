import QtQuick
import QtQuick.Layouts
import qs.Common
import qs.Widgets
import qs.Modules.Plugins

PopoutComponent {
    id: root

    property var headsetController: null
    property var mouseController: null
    property var pluginRoot: null
    property int activeTab: 0

    headerText: ""
    detailsText: ""
    focus: true
    spacing: 10

    function tr(text) {
        return I18n.trFor("deviceSettings", text);
    }

    function selectTab(index) {
        if (root.activeTab === index)
            return;
        headsetPopup.aboutVisible = false;
        mousePopup.aboutVisible = false;
        root.activeTab = index;
    }

    function toggleAbout() {
        if (root.activeTab === 0)
            headsetPopup.toggleAbout();
        else
            mousePopup.toggleAbout();
    }

    Shortcut {
        sequence: "Escape"
        context: Qt.WindowShortcut
        enabled: root.visible && root.activeTab === 1 && mousePopup.aboutVisible
        onActivated: mousePopup.aboutVisible = false
    }

    RowLayout {
        width: root.width
        height: 40
        spacing: 8

        StyledRect {
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            radius: 12
            color: Theme.background

            RowLayout {
                anchors.fill: parent
                anchors.margins: 3
                spacing: 3

                DsTab {
                    Layout.fillWidth: true
                    label: root.tr("Headset")
                    iconName: "headset_mic"
                    active: root.activeTab === 0
                    onClicked: root.selectTab(0)
                }

                DsTab {
                    Layout.fillWidth: true
                    label: root.tr("Mouse")
                    iconName: "mouse"
                    active: root.activeTab === 1
                    onClicked: root.selectTab(1)
                }
            }
        }

        DsIconButton {
            buttonSize: 40
            iconSize: 20
            buttonRadius: 10
            iconName: "info"
            foreground: Theme.surfaceTextSecondary
            background: Theme.background
            borderColor: Theme.withAlpha(Theme.outline, 0.24)
            tooltipText: root.tr("About device")
            onClicked: root.toggleAbout()
        }
    }

    HeadsetPopup {
        id: headsetPopup
        width: root.width
        visible: root.activeTab === 0
        controller: root.headsetController
        pluginRoot: root.pluginRoot
    }

    MousePopup {
        id: mousePopup
        width: root.width
        visible: root.activeTab === 1
        controller: root.mouseController
        pluginRoot: root.pluginRoot
    }
}
