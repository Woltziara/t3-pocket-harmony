const terminal = new Terminal({
  disableStdin: true,
  scrollback: 3000,
  allowProposedApi: false,
  fontFamily: 'monospace',
  fontSize: 10.5,
  cursorBlink: false,
  theme: { background: '#17191b', foreground: '#f2f3f4' }
})
terminal.open(document.getElementById('terminal'))
terminal.attachCustomKeyEventHandler(() => false)
window.terminalFont = size => {
  terminal.options.fontSize = size
  const host = document.getElementById('terminal')
  terminal.resize(Math.max(20, Math.floor(host.clientWidth / (size * 0.61))),
    Math.max(5, Math.floor(host.clientHeight / (size * 1.22))))
}
window.drawTerminal = (reset, data, cols, rows) => {
  if (reset) terminal.reset()
  if (cols > 0 && rows > 0 && (cols !== terminal.cols || rows !== terminal.rows)) {
    terminal.resize(cols, rows)
  }
  terminal.write(data)
}
