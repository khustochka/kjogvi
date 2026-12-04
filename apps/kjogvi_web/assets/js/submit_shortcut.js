// Cmd+Enter (macOS) / Ctrl+Enter submits the form the user is working in,
// from any field, including ones where plain Enter means something else
// (autocomplete pickers, textareas).
//
// "The form the user is working in" is the one holding the focused element,
// or, when nothing is focused, the one that last held focus: an Enter pick in
// an autocomplete blurs its input so the server can patch the chosen value,
// leaving focus on <body>.
//
// Only forms that submit somewhere (`phx-submit` or `action`) are submitted,
// so a `phx-change`-only filter form doesn't fall back to a native GET.
let lastFocused = null

document.addEventListener("focusout", (e) => {
  lastFocused = e.target
})

document.addEventListener("keydown", (e) => {
  if (e.key !== "Enter" || !(e.metaKey || e.ctrlKey) || e.defaultPrevented) return

  const active = document.activeElement
  const source = active && active !== document.body ? active : lastFocused
  const form = source && source.isConnected && source.closest("form")
  if (!form || !(form.hasAttribute("phx-submit") || form.hasAttribute("action"))) return

  e.preventDefault()
  form.requestSubmit()
})
