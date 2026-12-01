import QtQuick
import "../components"
import "../services"
import "../island/theme"
import "../i18n"

Page {
    id: page
    title: Lang.tr("Mouse & Touchpad")
    subtitle: Lang.tr("Pointer speed, scrolling, tap to click and gestures.")

    function v(k, d) { return Hypr.value(k, d) }
    Component.onCompleted: Hypr.refresh()

    Group {
        title: Lang.tr("Pointer")
        SRow {
            label: Lang.tr("Speed")
            hint: Lang.tr("0 = normal speed.")
            icon: "\u{F037D}"
            iconColor: "#8e8e93"
            Slide { from: -1; to: 1; stepSize: 0.05; decimals: 2; value: page.v("input.sensitivity", 0); onCommitted: x => Hypr.set("input.sensitivity", Math.round(x * 100) / 100) }
        }
        SRow {
            label: Lang.tr("Acceleration")
            hint: Lang.tr("Flat: the pointer always moves the same way (games).")
            Segmented {
                options: [{ label: Lang.tr("Adaptive"), value: "" }, { label: Lang.tr("Flat"), value: "flat" }]
                current: page.v("input.accel_profile", "") === "flat" ? "flat" : ""
                onPicked: x => Hypr.set("input.accel_profile", x === "" ? "adaptive" : x)
            }
        }
        SRow {
            label: Lang.tr("Natural scrolling (mouse)")
            Toggle { checked: page.v("input.natural_scroll", false); onToggled: x => Hypr.set("input.natural_scroll", x) }
        }
        SRow {
            label: Lang.tr("Scroll speed (mouse)")
            Slide { from: 0.2; to: 3; stepSize: 0.1; decimals: 1; value: page.v("input.scroll_factor", 1); onCommitted: x => Hypr.set("input.scroll_factor", Math.round(x * 10) / 10) }
        }
        SRow {
            label: Lang.tr("Left-handed mouse")
            Toggle { checked: page.v("input.left_handed", false); onToggled: x => Hypr.set("input.left_handed", x) }
        }
        SRow {
            label: Lang.tr("Focus follows the mouse")
            hint: Lang.tr("The window under the pointer becomes active without a click.")
            Toggle { checked: page.v("input.follow_mouse", 1) !== 0; onToggled: x => Hypr.set("input.follow_mouse", x ? 1 : 0) }
        }
        SRow {
            label: Lang.tr("Hide the pointer while typing")
            Toggle { checked: page.v("cursor.hide_on_key_press", false); onToggled: x => Hypr.set("cursor.hide_on_key_press", x) }
        }
        SRow {
            label: Lang.tr("Hide an idle pointer after")
            Slide { from: 0; to: 30; suffix: " s"; format: x => x === 0 ? Lang.tr("never") : Math.round(x) + " s"; value: page.v("cursor.inactive_timeout", 0); onCommitted: x => Hypr.set("cursor.inactive_timeout", Math.round(x)) }
        }
    }

    Group {
        title: Lang.tr("Touchpad")
        SRow {
            label: Lang.tr("Natural scrolling")
            hint: Lang.tr("Content follows your fingers, like on a phone.")
            icon: "\u{F0C49}"
            iconColor: "#8e8e93"
            Toggle { checked: page.v("input.touchpad.natural_scroll", true); onToggled: x => Hypr.set("input.touchpad.natural_scroll", x) }
        }
        SRow {
            label: Lang.tr("Tap to click")
            Toggle { checked: page.v("input.touchpad.tap_to_click", true); onToggled: x => Hypr.set("input.touchpad.tap_to_click", x) }
        }
        SRow {
            label: Lang.tr("Disable while typing")
            Toggle { checked: page.v("input.touchpad.disable_while_typing", true); onToggled: x => Hypr.set("input.touchpad.disable_while_typing", x) }
        }
        SRow {
            label: Lang.tr("Two-finger right click")
            hint: Lang.tr("Otherwise: click in the bottom-right corner.")
            Toggle { checked: page.v("input.touchpad.clickfinger_behavior", false); onToggled: x => Hypr.set("input.touchpad.clickfinger_behavior", x) }
        }
        SRow {
            label: Lang.tr("Middle click (both buttons at once)")
            Toggle { checked: page.v("input.touchpad.middle_button_emulation", true); onToggled: x => Hypr.set("input.touchpad.middle_button_emulation", x) }
        }
        SRow {
            label: Lang.tr("Scroll speed")
            Slide { from: 0.2; to: 3; stepSize: 0.1; decimals: 1; value: page.v("input.touchpad.scroll_factor", 1); onCommitted: x => Hypr.set("input.touchpad.scroll_factor", Math.round(x * 10) / 10) }
        }
    }

    Group {
        title: Lang.tr("Gestures")
        footer: Lang.tr("3 fingers left/right: switch workspace. 4 fingers up: overview, down: close it.")
        SRow {
            label: Lang.tr("3-finger swipe distance")
            hint: Lang.tr("Smaller = a shorter swipe is enough.")
            Slide { from: 150; to: 1000; stepSize: 25; suffix: " px"; value: page.v("gestures.workspace_swipe_distance", 400); onCommitted: x => Hypr.set("gestures.workspace_swipe_distance", Math.round(x)) }
        }
        SRow {
            label: Lang.tr("Invert direction")
            Toggle { checked: page.v("gestures.workspace_swipe_invert", true); onToggled: x => Hypr.set("gestures.workspace_swipe_invert", x) }
        }
    }
}
