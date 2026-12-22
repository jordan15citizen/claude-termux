# Renders the Markdown used in CHANGELOG.md for the terminal: headings, bullets,
# paragraphs, `code`, **bold** and links. Set width, acc, dim, bold and off with -v.
function flush_word() {
  if (word == "") return
  if (col > indent && col + 1 + wlen > width) {
    # less drops colours at the end of a line
    printf "%s\n%*s%s", off, indent, "", shown
    col = indent
  } else if (col > indent) {
    printf " "
    col++
  }
  printf "%s", word
  col += wlen
  shown = style
  word = ""
  wlen = 0
}

# prints text wrapped, starting at column at; later lines start there too
function wrap(text, at,    i, c, code, strong, link) {
  indent = col = at
  style = shown = ""
  for (i = 1; i <= length(text); i++) {
    c = substr(text, i, 1)
    if (c == " ") {
      flush_word()
    } else if (c == "`") {
      code = !code
      style = code ? acc : (strong ? bold : "")
      word = word off style
    } else if (!code && substr(text, i, 2) == "**") {
      strong = !strong
      style = strong ? bold : ""
      word = word off style
      i++
    } else if (!code && c == "[" && match(substr(text, i), /^\[[^]]*\]\([^)]*\)/)) {
      link = i + RLENGTH - 1
    } else if (link && substr(text, i, 2) == "](") {
      i = link
      link = 0
    } else {
      word = word c
      wlen++
    }
  }
  flush_word()
  printf "%s\n", off
}

function end_block() {
  if (block == "") return
  if (bullet) printf "  %s•%s ", acc, off
  else printf "  "
  wrap(block, bullet ? 4 : 2)
  block = ""
  bullet = 0
}

/^# /    { end_block(); printf "\n%s✻%s %s%s%s\n", acc, off, bold, substr($0, 3), off; next }
/^## /   {
  end_block()
  date = ""
  name = substr($0, 4)
  if (match(name, / - [0-9-]+$/)) {
    date = "  " substr(name, RSTART + 3)
    name = substr(name, 1, RSTART - 1)
  }
  gsub(/[][]/, "", name)
  rule = sprintf("%*s", width - 2, "")
  gsub(/ /, "─", rule)
  printf "\n  %s%s%s%s%s%s%s\n  %s%s%s\n", acc, bold, name, off, dim, date, off, dim, rule, off
  next
}
/^### /  { end_block(); printf "\n  %s%s%s\n", bold, substr($0, 5), off; next }
/^- /    { end_block(); bullet = 1; block = substr($0, 3); next }
/^[ \t]*$/ { end_block(); next }
{
  if (block == "") printf "\n"
  sub(/^ +/, "")
  block = block (block == "" ? "" : " ") $0
}
END { end_block() }
