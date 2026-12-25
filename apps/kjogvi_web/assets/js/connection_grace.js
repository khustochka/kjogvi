// Suppresses the connection-status bar (see app.css) while the tab is hidden and
// for a short while after it is shown again. Sockets routinely drop in background
// tabs, and Phoenix only reconnects them once the page is visible.
const GRACE_MS = 2000
const root = document.documentElement
let timer = null

function update() {
  clearTimeout(timer)
  if (document.visibilityState === "hidden") {
    root.setAttribute("data-connection-grace", "")
  } else {
    timer = setTimeout(() => root.removeAttribute("data-connection-grace"), GRACE_MS)
  }
}

document.addEventListener("visibilitychange", update)
// Chrome may not fire visibilitychange after unfreezing a tab:
// https://issues.chromium.org/issues/547062449
document.addEventListener("resume", update)
update()
