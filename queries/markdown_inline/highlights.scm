; extends

; mdorg's counters, [1/3] and [33%], are parsed as links, which hides their brackets.
; NOTE: a conceal can't be undone, only replaced: each bracket is "concealed" with itself
((shortcut_link
  "[" @markup.list.unchecked
  (link_text) @markup.list.unchecked) @_counter
  (#match? @_counter "^\\[\\d*(/\\d*|\\%)\\]$")
  (#set! priority 110))

((shortcut_link
  "[" @conceal) @_counter
  (#match? @_counter "^\\[\\d*(/\\d*|\\%)\\]$")
  (#set! @conceal conceal "[")
  (#set! priority 110))

((shortcut_link
  "]" @conceal) @_counter
  (#match? @_counter "^\\[\\d*(/\\d*|\\%)\\]$")
  (#set! @conceal conceal "]")
  (#set! priority 110))
