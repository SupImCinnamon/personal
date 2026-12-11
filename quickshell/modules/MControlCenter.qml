pragma Singleton
import Quickshell

// Which connections sub-page the control center is showing. Shared so both
// screens show the same page.
Singleton {
    id: root

    property string page: ""   // "" | wifi | ethernet | bluetooth | vpn

    function open(p) { page = p }
    function back() { page = "" }
    function reset() { page = "" }
}
