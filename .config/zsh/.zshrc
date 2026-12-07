#!/usr/bin/env sh

() {
  # generic interactive shell configuration
  . "${XDG_CONFIG_HOME:-$HOME/.config}/shell/interactive"

  # fn: cursor shape for different vi modes
  case "$TERM" in
    "linux")
      # cur_block="\x1b\x5b?6;$((8+4+2+1));$((37+0+8+4+2+1))\x63"
      cur_block="\x1b\x5b?6;15;52\x63"
      cur_beam="\x1b\x5b?2\x63"
    ;;
    *)
      cur_block="\033[2 q"
      cur_beam="\033[6 q"
    ;;
  esac

  # fn: zle widgets
  zle-keymap-select() {
    case "$KEYMAP" in
      "vicmd")
        echo -n "$cur_block"
      ;;
      "viins"|"main")
        echo -n "$cur_beam"
      ;;
    esac
  }

  zle -N "zle-keymap-select"

  zle-line-init() {
    if zle -K "viins"; then
      echo -n "$cur_beam"
    fi
  }

  zle -N "zle-line-init"

  # fn: expand alias in insert mode
  expand_alias() {
    zle "_expand_alias"
    zle "self-insert"
  }

  # fn: offer to set execute permission on shell scripts
  command_permission() {
    local cmd="${1#${1%%[![:space:]]*}}"
    cmd="${cmd%${cmd##*[![:space:]]}}"

    if [[ "$cmd" =~ ^\./ && -f "$cmd" && ! -x "$cmd" ]]; then
      read -rq "REPLY?File '${cmd}' is not an executable. Make it executable? (y/n) "

      if [[ "$REPLY" =~ ^[Yy]$ ]]; then
        if chmod +x "$cmd"; then
          echo
          echo "${cmd} is now an executable. You can try to rerun it."

          return
        fi
      fi

      echo

      unset "REPLY"
    fi
  }

  autoload -Uz "add-zsh-hook"
  add-zsh-hook "preexec" "command_permission"

  # fn: preexec
  preexec() {
    # increase inactivity timeout
    if [ "${TMOUT:-""}" != "0" ]; then
      TMOUT="5400"
    fi

    # prompt marking - OSC 133 ; C ST / FTCS_COMMAND_EXECUTED - the start of the command output / the end of the commandline
    print -Pn "\e]133;C\e\\"

    timethen=${(%):-%D{%s%3.}}
  }

  # keytimeout
  export KEYTIMEOUT="1"

  # inactivity timeout
  TMOUT="1600"

  # history file length in lines
  export SAVEHIST="500"

  # zsh opts
  setopt "SHARE_HISTORY" "APPEND_HISTORY" "HIST_EXPIRE_DUPS_FIRST" "AUTOCD" "PROMPT_SUBST" "INTERACTIVE_COMMENTS"
  disable "r"

  # enable colors
  autoload -Uz "colors"
  colors

  # remember last dir
  autoload -Uz "chpwd_recent_dirs" "cdr"
  add-zsh-hook "chpwd" "chpwd_recent_dirs"
  zstyle ":chpwd:*" "recent-dirs-file" "${XDG_CACHE_HOME:-$HOME/.cache}/zsh/chpwd-recent-dirs"

  # vcs_info git prompt
  autoload -Uz "vcs_info"
  zstyle ":vcs_info:*" "enable" "git"
  zstyle ":vcs_info:git:*" "formats" "$bg[white]$fg[black]  %b "

  ZLE_RPROMPT_INDENT="0"

  local exittime=""

  precmd() {
    # prompt marking - OSC 133 ; A ST / FTCS_PROMPT - the start of a prompt
    print -Pn "\e]133;A\e\\"

    local timenow=${(%):-%D{%s%3.}}

    if [ "${timethen:-""}" ]; then
      exittime=${(%):-%D{%T}}
    fi

    # set window title
    printf "\033]0;%s\007" "$PWD" &!

    local tmout_status=""
    if [ "${TMOUT:-""}" = "0" ]; then
      tmout_status="TMOUT0 ";
    fi

    # set RPROMPT prompt
    if [ "${timethen:-""}" ]; then
      local d_ms="$((timenow - timethen))"
      local  d_s="$((d_ms / 1000))"
      local   ms="$((d_ms % 1000))"
      local    s="$((d_s % 60))"
      local    m="$(((d_s / 60) % 60))"
      local    h="$((d_s / 3600))"

        if ((h > 0)); then elapsedtime="${h}h ${m}m ${s}s "                # 1h 1m 1s
      elif ((m > 0)); then elapsedtime="${m}m ${s}.$((ms / 100))s "        # 1m 12.3s
      elif ((s > 9)); then elapsedtime="${s}.${(l:2::0:)"$((ms / 10))"}s " # 12.34s
      elif ((s > 0)); then elapsedtime="${s}.${(l:3::0:)ms}s "             # 1.234s
      else                 elapsedtime="${ms}ms "                          # 1ms
      fi

      unset timethen
    fi

    RPROMPT="%F{8}${tmout_status}${elapsedtime}${exittime}%(?.. %F{1}(%?%))%f%F{3}%(1j. [%j].)"

    vcs_info
  }

  # set PROMPT (PS1) prompt
  if [ "$USER" = "root" ]; then
    local role_params=("magenta" "#")
  else
    local role_params=("cyan" "$")
  fi

  local userhost="%{$bg[$role_params[1]] $fg[black]%}%n@%M %{$reset_color%}"
  local ssh_variables="${SSH_CLIENT:-""}${SSH_CONNECTION:-""}${SSH_TTY:-""}"
  local ssh_status="${ssh_variables:+"%{$bg[blue]$fg[black]%} SSH %{$reset_color%}"}"
  local vcs_info="\$vcs_info_msg_0_%{$reset_color%}"
  local cwd_path="%{$bg[white]$fg[black]%} %/ %{$reset_color%}"
  local prompt_symbol="%{$fg[$role_params[1]]%}$role_params[2]%{$reset_color%} "
  local lf="${LF_LEVEL:+"%{$bg[green]$fg[black]%} lf(${LF_LEVEL}) %{$reset_color%}"}"

  PROMPT="${lf}${userhost}${ssh_status}${vcs_info}${cwd_path}
${prompt_symbol}"

  # auto/tab completion
  setopt "GLOB_COMPLETE" "LIST_PACKED" "LIST_ROWS_FIRST" "LIST_TYPES"

  autoload -Uz "compinit"

  local statcmd=("stat" "-c" '%Y')

  case "$OSTYPE" in
    "darwin"*)
      statcmd=("/usr/bin/stat" "-f" '%m')
    ;;
  esac

  local zcompdump="${ZDOTDIR:-"$HOME"}/.zcompdump"
  local zcompdump_age_max_s="604800" # 24h = 86400s, 1h = 3600s

  local tmp=${(%):-%D{%s}}
  if [[ ! -f "$zcompdump" || "$(($tmp - "$(LOCALE=C "${statcmd[@]}" "$zcompdump")"))" -gt "$zcompdump_age_max_s" ]]; then
    compinit
  else
    compinit -C
  fi

  {
    # compile zcompdump, if modified, to increase startup speed.
    if [[ -s "$zcompdump" ]] && [[ ! -s "${zcompdump}.zwc" || "$zcompdump" -nt "${zcompdump}.zwc" ]]; then
      zcompile "$zcompdump"
    fi
  } &! # execute code in the background to not affect the current session

  zstyle -e ':completion:*:default' 'list-colors' 'BASE_OF_PREFIX="${PREFIX##*/}" && reply=("${BASE_OF_PREFIX:+=(#b)($BASE_OF_PREFIX)(*)=0=1;35=0}:$LS_COLORS")'
  zstyle ':completion:*' 'completer' '_expand_alias' '_complete' '_approximate' '_ignored'
  zstyle ':completion:*' 'matcher-list' '' 'm:{a-zA-Z}={A-Za-z}' 'r:|[._-]=* r:|=*' 'l:|=* r:|=*'
  zstyle ':completion:*' 'menu' 'yes' 'select'
  zstyle ':completion:*:descriptions' 'format' '%F{8}-- %d --%f'
  zmodload "zsh/complist"
  _comp_options+=("globdots") # include hidden files

  # use vim keys in tab complete menu
  bindkey -M "menuselect" "h" "vi-backward-char"
  bindkey -M "menuselect" "k" "vi-up-line-or-history"
  bindkey -M "menuselect" "l" "vi-forward-char"
  bindkey -M "menuselect" "j" "vi-down-line-or-history"
  bindkey -M "menuselect" "^[[Z" "reverse-menu-complete"
  bindkey -v "^?" "backward-delete-char"

  # vi mode
  bindkey -v

  # use alt-enter to enter a new line in insert mode
  bindkey '^[^M' "self-insert-unmeta"

  # cycle through history based on entered prefix
  autoload -Uz "history-search-end"
  zle -N "history-beginning-search-backward-end" "history-search-end"
  zle -N "history-beginning-search-forward-end" "history-search-end"
  bindkey "^[[A" "history-beginning-search-backward-end"
  bindkey "^[[B" "history-beginning-search-forward-end"

  # edit line in editor
  autoload "edit-command-line"
  zle -N "edit-command-line"
  bindkey "^e" "edit-command-line"
  bindkey -a "^e" "edit-command-line"

  # configure fzf
  ## cd with fzf
  bindkey -s '^f' '^ucd "$(dirname "$(fzf)")"\n'
  bindkey -M vicmd -s '^f' 'i^ucd "$(dirname "$(fzf)")"\n'

  ## search history with fzf
  fzf_search_history() {
    BUFFER="$(fc -l -n "1" | uniq | fzf --no-preview --tac --query "$LBUFFER")"
    CURSOR="$#BUFFER"
    zle "reset-prompt"
  }

  zle -N "fzf_search_history"
  bindkey "^k" "fzf_search_history"

  # configure zsh-system-clipboard
  unset ZSH_SYSTEM_CLIPBOARD_METHOD

  case "$OSTYPE" in
    "linux"*)
      if [ "$UID" -ge "1000" ]; then
        if [ "${DISPLAY:-""}" ] && [ -z "${WAYLAND_DISPLAY:-""}" ]; then
          export ZSH_SYSTEM_CLIPBOARD_METHOD="xcc"
        elif [ "${WAYLAND_DISPLAY:-""}" ]; then
          export ZSH_SYSTEM_CLIPBOARD_METHOD="wlc"
        elif [ "${TMUX:-""}" ]; then
          export ZSH_SYSTEM_CLIPBOARD_METHOD="tmux"
        fi
      else
        if [ "${TMUX:-""}" ]; then
          export ZSH_SYSTEM_CLIPBOARD_METHOD="tmux"
        fi
      fi

      if [ "${ZSH_SYSTEM_CLIPBOARD_METHOD:-""}" ]; then
        if [ "${TMUX:-""}" ]; then
          export ZSH_SYSTEM_CLIPBOARD_TMUX_SUPPORT="true"
        fi

        . "${XDG_DATA_HOME:-$HOME/.local/share}/zsh/plugins/zsh-system-clipboard/zsh-system-clipboard.zsh"
      fi
    ;;
    *)
      if [ "${TMUX:-""}" ]; then
        export ZSH_SYSTEM_CLIPBOARD_TMUX_SUPPORT="true"
      fi

      . "${XDG_DATA_HOME:-$HOME/.local/share}/zsh/plugins/zsh-system-clipboard/zsh-system-clipboard.zsh"
    ;;
  esac

  if [ "${BREW_PREFIX:-""}" ]; then
    # use homebrew site-functions
    fpath[1,0]="${BREW_PREFIX}/share/zsh/site-functions"

    # completion plugins on macos
    # . "${BREW_PREFIX}/opt/fzf/shell/completion.zsh" 2> "/dev/null"
    # . "${BREW_PREFIX}/opt/pyenv/completions/pyenv.zsh" 2> "/dev/null"
  fi

  # git-completion plugin
  fpath=($fpath "${XDG_DATA_HOME:-$HOME/.local/share}/git-completion/zsh")

  . "${XDG_DATA_HOME:-$HOME/.local/share}/zsh/plugins/fast-syntax-highlighting/fast-syntax-highlighting.plugin.zsh"


  zcompile "${XDG_CONFIG_HOME:-$HOME/.config}/shell/interactive"

  {
    for module in "${XDG_CONFIG_HOME:-$HOME/.config}/shell/alias" "${XDG_CONFIG_HOME:-$HOME/.config}/shell/gui" "${XDG_CONFIG_HOME:-$HOME/.config}/shell/env" "${XDG_CONFIG_HOME:-$HOME/.config}/shell/interactive" "${XDG_CONFIG_HOME:-$HOME/.config}/shell/login" "${XDG_CONFIG_HOME:-$HOME/.config}/shell/logout" "${XDG_CONFIG_HOME:-$HOME/.config}/zsh/.zshrc" "${XDG_CONFIG_HOME:-$HOME/.config}/zsh/.zshenv" "${XDG_CONFIG_HOME:-$HOME/.config}/zsh/.zlogin" "${XDG_CONFIG_HOME:-$HOME/.config}/zsh/.zlogout" "${XDG_DATA_HOME:-$HOME/.local/share}/zsh/plugins/fast-syntax-highlighting/fast-syntax-highlighting.plugin.zsh" "${XDG_DATA_HOME:-$HOME/.local/share}/zsh/plugins/zsh-system-clipboard/zsh-system-clipboard.zsh" "${XDG_DATA_HOME:-$HOME/.local/share}/git-completion/git-completion.plugin.zsh"; do
      if [[ -s "$module" ]] && [[ ! -s "${module}.zwc" || "$module" -nt "${module}.zwc" ]]; then
        zcompile "$module"
      fi
    done
  } &!
}
