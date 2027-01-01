const terminal = new Terminal({
  disableStdin: true,
  scrollback: 3000,
  allowProposedApi: false,
  fontFamily: 'monospace',
  fontSize: 14,
  cursorBlink: false,
  theme: { background: '#17191b', foreground: '#f2f3f4' }
})
terminal.open(document.getElementById('terminal'))
terminal.attachCustomKeyEventHandler(() => false)
window.drawTerminal = (reset, data, cols, rows) => {
  if (reset) terminal.reset()
  if (cols > 0 && rows > 0 && (cols !== terminal.cols || rows !== terminal.rows)) {
    terminal.resize(cols, rows)
  }
  terminal.write(data)
}
