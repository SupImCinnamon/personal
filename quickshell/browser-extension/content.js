(() => {
  "use strict";

  const OTP_HINT = /(otp|one[\s-]?time|verification|verify|security|auth|login|log[\s-]?in|sign[\s-]?in|email|sms|2fa|mfa|passcode|code)/i;
  const CODE_HINT = /(code|token|otp|passcode|pin|digits)/i;
  const BAD_FIELD = /(promo|coupon|discount|voucher|gift|search|zip|postal|phone|tel|country|currency|amount|price|quantity|username|password)/i;
  const EMAIL_HINT = /(email|e-mail|inbox|mailbox|courriel|bo[iî]te de r[ée]ception|e-mailadres|postvak)/i;
  const CODE_PAGE_HINT = /(code|verification|verify|login|sign[\s-]?in|otp|passcode|v[ée]rification|connexion|verificatie|aanmelden|eenmalig)/i;
  const SEND_HINT = /(sent|send|check your|enter|delivered|arrive|envoy[ée]|verzonden|gestuurd|ontvangen)/i;
  const BUTTON_HINT = /((send|email|text|get|request|resend).{0,35}(code|link))|((code|link).{0,35}(email|send|resend))/i;

  let sent = false;
  let debounce = null;
  let retries = 0;

  function visible(element) {
    if (!element) return false;
    try {
      const style = getComputedStyle(element);
      if (style.display === "none" || style.visibility === "hidden" || Number(style.opacity) === 0)
        return false;
      const rect = element.getBoundingClientRect();
      return rect.width > 0 && rect.height > 0;
    } catch (e) {
      return false;
    }
  }

  function fieldText(input) {
    return [
      input.name || "",
      input.id || "",
      input.placeholder || "",
      input.getAttribute("aria-label") || "",
      input.getAttribute("autocomplete") || "",
      input.getAttribute("data-testid") || "",
      input.getAttribute("data-test") || ""
    ].join(" ");
  }

  function labelText(input) {
    const parts = [];
    try {
      if (input.labels) {
        for (const label of input.labels) parts.push(label.innerText || "");
      }
      const parent = input.closest("label");
      if (parent) parts.push(parent.innerText || "");
    } catch (e) {}
    return parts.join(" ").slice(0, 400);
  }

  function pageText() {
    const body = document.body;
    return body ? (body.innerText || "").slice(0, 40000) : "";
  }

  function hasEmailHint() {
    const text = pageText();
    return EMAIL_HINT.test(text) && (CODE_PAGE_HINT.test(text) || SEND_HINT.test(text));
  }

  function isOtpInput(input) {
    if (!(input instanceof HTMLInputElement) || !visible(input)) return false;
    const type = (input.type || "text").toLowerCase();
    if (type !== "text" && type !== "tel" && type !== "number") return false;
    const autocomplete = (input.autocomplete || "").toLowerCase();
    if (autocomplete === "one-time-code") return true;

    const hint = (fieldText(input) + " " + labelText(input)).toLowerCase();
    if (BAD_FIELD.test(hint)) return false;
    if (OTP_HINT.test(hint) && CODE_HINT.test(hint)) return true;

    const max = Number(input.maxLength);
    if ((input.inputMode === "numeric" || type === "tel") && max >= 4 && max <= 8 && hasEmailHint())
      return true;

    return false;
  }

  function hasNumericCandidate() {
    for (const input of document.querySelectorAll('input[inputmode="numeric"], input[type="tel"]')) {
      if (isOtpInput(input)) return true;
      const max = Number(input.maxLength);
      if (visible(input) && !BAD_FIELD.test(fieldText(input)) && max >= 4 && max <= 8)
        return true;
    }
    return false;
  }

  function arm(reason) {
    if (sent) return;
    sent = true;
    try {
      const message = {
        type: "arm-email-code",
        origin: location.hostname,
        url: location.href.slice(0, 500),
        title: document.title.slice(0, 200),
        reason: reason
      };
      browser.runtime.sendMessage(message).catch(() => {});
    } catch (e) {}
  }

  function check() {
    if (sent) return;

    for (const input of document.querySelectorAll("input")) {
      if (isOtpInput(input)) {
        arm("otp-field");
        return;
      }
    }

    if (!hasNumericCandidate()) return;
    if (hasEmailHint()) arm("email-code-page");
  }

  function scheduleCheck(delay) {
    if (debounce) clearTimeout(debounce);
    debounce = setTimeout(check, delay || 400);
  }

  if (!document.documentElement) return;

  const observer = new MutationObserver(() => scheduleCheck(350));
  observer.observe(document.documentElement, {
    childList: true,
    subtree: true,
    attributes: true,
    attributeFilter: ["type", "name", "id", "placeholder", "autocomplete", "inputmode", "maxlength"]
  });

  document.addEventListener("click", event => {
    const target = event.target;
    if (!(target instanceof Element)) return;
    const button = target.closest("button, a, [role='button'], input[type='submit']");
    if (!button) return;
    const text = ((button.innerText || button.value || "") + " " + (button.getAttribute("aria-label") || ""))
      .toLowerCase().slice(0, 200);
    if (BUTTON_HINT.test(text)) arm("send-button");
  }, true);

  document.addEventListener("submit", event => {
    const form = event.target;
    if (!(form instanceof HTMLFormElement)) return;
    const email = form.querySelector(
      'input[type="email"], input[autocomplete="email"], input[name*="email" i], input[id*="email" i]'
    );
    if (email && hasEmailHint()) arm("email-form");
  }, true);

  // A code field that was already in the DOM but revealed by CSS is caught
  // when the user focuses it, without observing every class change on the page.
  document.addEventListener("focusin", () => scheduleCheck(150), true);
  window.addEventListener("pageshow", () => scheduleCheck(150));

  check();
  setTimeout(check, 1200);

  // Keep checking briefly for slow client-side login flows, then rely on the
  // MutationObserver so idle pages cost nothing.
  const interval = setInterval(() => {
    retries += 1;
    if (sent || retries > 36) {
      clearInterval(interval);
      return;
    }
    check();
  }, 5000);
})();
