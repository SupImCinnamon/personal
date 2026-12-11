import Quickshell.Io
import qs.bar
import qs.modules

IpcHandler {
    target: "island"

    function appLauncherOpen(): void { Island.open("appLauncher") }
    function appLauncherClose(): void { Island.close("appLauncher") }
    function appLauncherToggle(): void { Island.toggle("appLauncher") }

    function clipboardOpen(): void { Island.open("clipboard") }
    function clipboardClose(): void { Island.close("clipboard") }
    function clipboardToggle(): void { Island.toggle("clipboard") }

    // Capture the focused window first so the vault can suggest matching entries.
    function vaultOpen(): void { MVault.captureContext(); Island.open("vault") }
    function vaultClose(): void { Island.close("vault") }
    function vaultToggle(): void {
        if (Island.panel !== "vault") MVault.captureContext()
        Island.toggle("vault")
    }
    function vaultLock(): void { MVault.lock() }

    function controlCenterToggle(): void { Island.toggle("controlCenter") }

    // Called by the Firefox extension's native messaging host.
    function emailCodeArmFrom(source: string): void {
        MEmailCode.arm(source)
        Island.open("emailCode")
    }

    function emailCodeArm(): void {
        MEmailCode.arm("")
        Island.open("emailCode")
    }

    function emailCodeToggle(): void {
        if (Island.panel === "emailCode") {
            Island.close("emailCode")
            return
        }
        if (!MEmailCode.armed && !MEmailCode.hasCode)
            MEmailCode.arm("")
        Island.open("emailCode")
    }

    function emailCodeDisarm(): void {
        MEmailCode.dismiss()
        Island.close("emailCode")
    }

    function emailCodeCheck(): void {
        MEmailCode.checkNow()
    }

    // Non-secret diagnostics for checking detection latency.
    function emailCodeInfo(): string {
        return JSON.stringify({
            state: MEmailCode.state,
            armed: MEmailCode.armed,
            hasCode: MEmailCode.hasCode,
            source: MEmailCode.source,
            receivedAt: MEmailCode.receivedAt,
            detectedAt: MEmailCode.detectedAt,
            lastLatencyMs: MEmailCode.lastLatencyMs,
            now: Date.now()
        })
    }



    // Called by scripts/shake_detect.py
    function shake(): void { Island.shaking = true }
    function release(): void { Island.shaking = false }
}
