import QtQuick 2.0
import Nemo.DBus 2.0

// Session D-Bus receiver for TechSuite Universal Intents (org.techsuite.Calendar).
// Loaded via Loader in harbour-tech-calendar.qml so the app stays resilient even
// if Nemo.DBus is unavailable or Sailjail blocks D-Bus ownership.
Item {
    id: dbusBridge
    visible: false
    width: 0
    height: 0

    DBusAdaptor {
        service: "org.techsuite.Calendar"
        iface: "org.techsuite.Calendar"
        path: "/calendar"

        function draftEvent(payloadJson) {
            appWindow.handleIncomingDraftJson(String(payloadJson || ""))
        }

        function importIcsFile(filePath) {
            appWindow.handleIncomingIcsFile(String(filePath || ""))
        }

        function openUrl(uri) {
            appWindow.handleIncomingUri(String(uri || ""))
        }

        function ping() {
            // Reachability probe for TechSuite senders (FishMessage, Tech-Web, etc.)
        }
    }
}
