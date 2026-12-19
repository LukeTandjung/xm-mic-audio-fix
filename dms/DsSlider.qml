import QtQuick
import qs.Common
import qs.Widgets

Item {
    id: root

    property real minimum: 0
    property real maximum: 100
    property real step: 1
    property real value: 0
    property bool interactive: true
    property color fillColor: Theme.primary
    property color trackColor: Theme.withAlpha(Theme.outline, 0.35)
    property color thumbColor: Theme.surfaceText
    property real controlHeight: 24
    property bool isDragging: false
    property real dragValue: 0
    property string accessibleName: ""

    signal sliderValueChanged(real newValue)
    signal sliderDragFinished(real newValue)

    readonly property bool available: root.interactive && root.maximum > root.minimum
    readonly property real currentValue: root.isDragging
        ? root.dragValue
        : Math.max(root.minimum, Math.min(root.maximum, root.value))
    readonly property real ratio: root.maximum > root.minimum
        ? (root.currentValue - root.minimum) / (root.maximum - root.minimum)
        : 0
    readonly property real thumbSize: 14
    readonly property real usableWidth: Math.max(0, width - root.thumbSize)
    readonly property real thumbX: root.available
        ? Math.max(0, Math.min(root.usableWidth, root.ratio * root.usableWidth))
        : 0
    readonly property real centerX: root.available ? root.thumbX + root.thumbSize / 2 : root.thumbSize / 2

    implicitWidth: 120
    implicitHeight: root.controlHeight
    opacity: root.interactive ? 1 : 0.55
    activeFocusOnTab: root.available

    function clampValue(value) {
        const clamped = Math.max(root.minimum, Math.min(root.maximum, value));
        if (root.step > 0) {
            const steps = Math.round((clamped - root.minimum) / root.step);
            return Math.max(root.minimum, Math.min(root.maximum, root.minimum + steps * root.step));
        }
        return clamped;
    }

    function valueAtX(px) {
        if (root.usableWidth <= 0)
            return root.minimum;
        const ratio = Math.max(0, Math.min(1, (px - root.thumbSize / 2) / root.usableWidth));
        return root.clampValue(root.minimum + ratio * (root.maximum - root.minimum));
    }

    function beginDrag(px) {
        root.isDragging = true;
        root.dragValue = root.valueAtX(px);
        root.sliderValueChanged(root.dragValue);
    }

    function updateDrag(px) {
        const next = root.valueAtX(px);
        if (next === root.dragValue)
            return;
        root.dragValue = next;
        root.sliderValueChanged(root.dragValue);
    }

    function finishDrag() {
        if (!root.isDragging)
            return;
        const finalValue = root.dragValue;
        root.isDragging = false;
        root.sliderDragFinished(finalValue);
    }

    function cancelDrag() {
        root.isDragging = false;
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: 6
        radius: 3
        color: root.trackColor
    }

    Rectangle {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        height: 6
        radius: 3
        width: root.available ? root.centerX : 0
        color: root.fillColor
    }

    Rectangle {
        width: root.thumbSize
        height: root.thumbSize
        radius: root.thumbSize / 2
        anchors.left: parent.left
        anchors.leftMargin: root.thumbX
        anchors.verticalCenter: parent.verticalCenter
        color: root.available ? root.thumbColor : Theme.withAlpha(Theme.surfaceText, 0.35)
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        enabled: root.available
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onPressed: mouse => {
            root.forceActiveFocus();
            root.beginDrag(mouse.x);
        }
        onPositionChanged: mouse => {
            if (pressed)
                root.updateDrag(mouse.x);
        }
        onReleased: root.finishDrag()
        onCanceled: root.cancelDrag()
    }

    Accessible.role: Accessible.Slider
    Accessible.name: root.accessibleName
    Keys.onPressed: event => {
        let next = root.currentValue;
        let handled = true;
        switch (event.key) {
        case Qt.Key_Left:
        case Qt.Key_Down:
            next -= root.step;
            break;
        case Qt.Key_Right:
        case Qt.Key_Up:
            next += root.step;
            break;
        case Qt.Key_PageDown:
            next -= root.step * 10;
            break;
        case Qt.Key_PageUp:
            next += root.step * 10;
            break;
        case Qt.Key_Home:
            next = root.minimum;
            break;
        case Qt.Key_End:
            next = root.maximum;
            break;
        default:
            handled = false;
            break;
        }
        if (!handled || !root.available)
            return;
        next = root.clampValue(next);
        if (next === root.currentValue) {
            event.accepted = true;
            return;
        }
        root.sliderValueChanged(next);
        root.sliderDragFinished(next);
        event.accepted = true;
    }
}
