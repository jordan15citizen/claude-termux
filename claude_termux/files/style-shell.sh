# claude-termux style: sourced from ~/.bashrc (and ~/.zshrc in Termux), in Debian and in
# Termux itself (installed by `claude-termux style`; removed by `claude-termux style undo`).
# Interactive shells only, and never inside Claude Code, so aliases cannot
# change the output Claude reads from its own Bash tool.
case $- in
  *i*)
    if [ -z "${CLAUDECODE:-}" ]; then
      sh_name=bash
      [ -n "${ZSH_VERSION:-}" ] && sh_name=zsh
      export BAT_THEME="${BAT_THEME:-ansi}" # follow the terminal palette (Catppuccin Mocha in Termux)
      if command -v eza >/dev/null 2>&1; then
        alias ls='eza --group-directories-first'
        alias ll='eza -l --git --group-directories-first'
        alias la='eza -la --git --group-directories-first'
        alias tree='eza --tree'
      fi
      if command -v bat >/dev/null 2>&1; then
        alias cat='bat --paging=never'
      elif command -v batcat >/dev/null 2>&1; then
        alias cat='batcat --paging=never'
      fi
      if command -v zoxide >/dev/null 2>&1; then
        eval "$(zoxide init $sh_name)"
      fi
      if command -v starship >/dev/null 2>&1; then
        export STARSHIP_CONFIG="$HOME/.config/claude-termux/starship.toml"
        eval "$(starship init $sh_name)"
      fi
    fi
    ;;
esac
