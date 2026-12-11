const HOST = "email_code_watcher";
const ARM_COOLDOWN_MS = 3000;

let lastArmAt = 0;
let lastOrigin = "";
let badgeTimer = null;

function originOf(value) {
  try {
    return new URL(value).hostname.slice(0, 120);
  } catch (e) {
    return String(value || "").replace(/[^\w.\-:\[\]]/g, "").slice(0, 120);
  }
}

async function setBadge(text, color, clearAfter) {
  try {
    await browser.action.setBadgeBackgroundColor({ color: color });
    await browser.action.setBadgeText({ text: text });
    if (badgeTimer) clearTimeout(badgeTimer);
    badgeTimer = setTimeout(() => {
      browser.action.setBadgeText({ text: "" }).catch(() => {});
    }, clearAfter);
  } catch (e) {
    // Badge support is cosmetic.
  }
}

async function arm(origin, reason) {
  const host = originOf(origin);
  const now = Date.now();
  if (now - lastArmAt < ARM_COOLDOWN_MS && host === lastOrigin) return;
  lastArmAt = now;
  lastOrigin = host;

  try {
    const response = await browser.runtime.sendNativeMessage(HOST, {
      action: "arm",
      origin: host,
      reason: String(reason || "").slice(0, 40)
    });
    if (response && response.ok === false) throw new Error(response.error || "native host failed");
    setBadge("●", "#3cce5f", 3500);
  } catch (e) {
    // The host is missing or Quickshell is not running.  The badge is the only
    // visible feedback, and never includes page content.
    setBadge("!", "#ff4e46", 6000);
  }
}

browser.runtime.onMessage.addListener((message, sender) => {
  if (!message || message.type !== "arm-email-code") return;
  const origin = message.origin || (sender && sender.origin) || "";
  arm(origin, message.reason);
});

browser.action.onClicked.addListener(async (tab) => {
  arm(tab && tab.url ? tab.url : "", "toolbar");
});
