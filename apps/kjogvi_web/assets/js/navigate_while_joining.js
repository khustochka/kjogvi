// Turns a live link clicked before the LiveView has joined into a full page load.
//
// LiveView can't patch until the join completes, and falls back to reloading the
// current URL, which loses the click. `navigate` links would only wait for the
// outgoing page's mount to finish first.
export default function navigateWhileJoining(liveSocket) {
  window.addEventListener("phx:before-navigate", event => {
    const {href, pop} = event.detail
    // On back/forward the URL has already changed, and LiveView remounts by itself.
    if (pop || !liveSocket.main || liveSocket.main.isConnected()) return

    event.preventDefault()
    // As LiveView does for regular links: drop the socket, abandoning the join.
    // Internal API, hence optional.
    liveSocket.unload?.()
    window.location.href = href
  })
}
