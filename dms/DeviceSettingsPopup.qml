import QtQuick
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

    function tr(text) {
        return I18n.trFor("deviceSettings", text);
    }

    Item {
        width: root.width
        height: Theme.buttonHeightM + Theme.spacingS

        DankButtonGroup {
            id: deviceTabs
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: Theme.buttonHeightM
            buttonHeight: Theme.buttonHeightM
            fillWidth: true
            model: [
                { "text": root.tr("Headset"), "icon": "headset_mic" },
                { "text": root.tr("Mouse"), "icon": "mouse" }
            ]
            currentIndex: root.activeTab
            onSelectionChanged: function(index, selected) {
                if (selected)
                    root.activeTab = index;
            }
        }
    }

    HeadsetPopup {
        width: root.width
        visible: root.activeTab === 0
        controller: root.headsetController
        pluginRoot: root.pluginRoot
    }

    MousePopup {
        width: root.width
        visible: root.activeTab === 1
        controller: root.mouseController
        pluginRoot: root.pluginRoot
    }
}
