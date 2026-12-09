#!/usr/bin/env sh

() {
  local cfg="${XDG_CONFIG_HOME:-$HOME/.config}"
  local data="${XDG_DATA_HOME:-$HOME/.local/share}"
  local cache="${XDG_CACHE_HOME:-$HOME/.cache}"

  # generic interactive shell configuration
  . "${cfg}/shell/interactive"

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
    if [[ "$TMOUT" != "0" ]]; then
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

  # remember last dir
  autoload -Uz "chpwd_recent_dirs" "cdr"
  add-zsh-hook "chpwd" "chpwd_recent_dirs"
  zstyle ":chpwd:*" "recent-dirs-file" "${cache}/zsh/chpwd-recent-dirs"

  # vcs_info git prompt
  autoload -Uz "vcs_info"
  zstyle ":vcs_info:*" "enable" "git"
  zstyle ':vcs_info:git:*' "formats" '%K{white}%F{black}  %b '

  typeset -g _zsh_vcs_fd=0

  _zsh_vcs_callback() {
    local fd=$1
    zle -F "$fd"

    # Read the formatted vcs_info string from the background worker
    local new_vcs
    IFS= read -r -u "$fd" new_vcs
    exec {fd}<&-
    _zsh_vcs_fd=0

    # Only trigger a prompt redraw if the Git branch/status actually changed
    if [[ $vcs_info_msg_0_ != $new_vcs ]]; then
      vcs_info_msg_0_=$new_vcs
      zle && zle reset-prompt
    fi
  }

  _zsh_vcs_async() {
    # If a previous slow git check is still running, cancel and close its FD
    if (( _zsh_vcs_fd )); then
      zle -F "$_zsh_vcs_fd"
      exec {_zsh_vcs_fd}<&-
      _zsh_vcs_fd=0
    fi

    # Spawn vcs_info in a background subshell piped to a dynamic file descriptor
    exec {_zsh_vcs_fd}< <(
      vcs_info
      print -r -- "$vcs_info_msg_0_"
    )
    zle -F "$_zsh_vcs_fd" _zsh_vcs_callback
  }

  add-zsh-hook precmd _zsh_vcs_async

  ZLE_RPROMPT_INDENT="0"

  local exittime=""

  precmd() {
    # prompt marking - OSC 133 ; A ST / FTCS_PROMPT - the start of a prompt
    print -Pn "\e]133;A\e\\"

    local timenow=${(%):-%D{%s%3.}}

    if [[ "${timethen:-""}" ]]; then
      exittime=${(%):-%D{%T}}
    fi

    # set window title
    printf "\033]0;%s\007" "$PWD" &!

    local tmout_status=""
    if [[ "$TMOUT" = "0" ]]; then
      tmout_status="TMOUT0 ";
    fi

    # set RPROMPT prompt
    if [[ "${timethen:-""}" ]]; then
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

  () {
    local role_color
    (( EUID == 0 )) && role_color=magenta || role_color=cyan

    local lf=${LF_LEVEL:+"%K{green}%F{black} lf(${LF_LEVEL}) %f%k"}
    local userhost="%K{$role_color} %F{black}%n@%M %f%k"
    local ssh_status=${${SSH_CLIENT:-${SSH_CONNECTION:-$SSH_TTY}}:+"%K{blue}%F{black} SSH %f%k"}
    local vcs_info='${vcs_info_msg_0_}'
    local cwd_path='%K{white}%F{black} %/ %f%k'
    local prompt_symbol="%F{$role_color}%#%f "

    PROMPT="${lf}${userhost}${ssh_status}${vcs_info}${cwd_path}"$'\n'"${prompt_symbol}"
  }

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

  if [[ -n ${zcompdump}(#qN.mh+24) ]]; then
    compinit -d "$zcompdump"
  else
    compinit -C -d "$zcompdump"
  fi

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

  if [[ "$BREW_PREFIX" ]]; then
    # use homebrew site-functions
    fpath[1,0]="${BREW_PREFIX}/share/zsh/site-functions"

    # completion plugins on macos
    # . "${BREW_PREFIX}/opt/fzf/shell/completion.zsh" 2> "/dev/null"
    # . "${BREW_PREFIX}/opt/pyenv/completions/pyenv.zsh" 2> "/dev/null"
  fi

  # git-completion plugin
  fpath=($fpath "${data}/git-completion/zsh")

  typeset -ga _zsh_defer_queue=(
    '_zsh_load_clipboard'
    '_zsh_load_fsh'
  )

  _zsh_load_clipboard() {
    unfunction _zsh_load_clipboard
    local data=${XDG_DATA_HOME:-$HOME/.local/share}

    case $OSTYPE in
      linux*)
        if (( UID >= 1000 )) && [[ -n $WAYLAND_DISPLAY ]]; then
          ZSH_SYSTEM_CLIPBOARD_METHOD=wlc
        elif (( UID >= 1000 )) && [[ -n $DISPLAY ]]; then
          ZSH_SYSTEM_CLIPBOARD_METHOD=xcc
        elif [[ -n $TMUX ]]; then
          ZSH_SYSTEM_CLIPBOARD_METHOD=tmux
        else
          return
        fi
        ;;
    esac

    [[ -n $TMUX ]] && ZSH_SYSTEM_CLIPBOARD_TMUX_SUPPORT=true
    . "$data/zsh/plugins/zsh-system-clipboard/zsh-system-clipboard.zsh"
  }

  _zsh_load_fsh() {
    unfunction _zsh_load_fsh
    local data=${XDG_DATA_HOME:-$HOME/.local/share}
    . "$data/zsh/plugins/fast-syntax-highlighting/fast-syntax-highlighting.plugin.zsh"
  }

  _zsh_defer_worker() {
    local fd=$1
    zle -F "$fd"
    exec {fd}<&-

    # Pop and execute the next task in the queue
    local next=${_zsh_defer_queue[1]}
    shift _zsh_defer_queue
    eval "$next"

    # Refresh ZLE buffer if you already started typing
    zle && zle -R

    # Re-arm the event loop for the next tick if tasks remain, otherwise clean up
    if (( ${#_zsh_defer_queue} )); then
      exec {fd}</dev/null
      zle -F "$fd" _zsh_defer_worker
    else
      unset _zsh_defer_queue
      unfunction _zsh_defer_worker
    fi
  }

  # Kick off tick 1 after the first prompt renders
  () {
    local fd
    exec {fd}</dev/null
    zle -F "$fd" _zsh_defer_worker
  }

  {
    setopt extended_glob local_options
    local cfg=${XDG_CONFIG_HOME:-$HOME/.config}
    local data=${XDG_DATA_HOME:-$HOME/.local/share}
    local module
    local -a modules=(
      "$cfg"/shell/{alias,env,gui,interactive,login,logout}(.N)
      "$cfg"/zsh/.{zlogin,zlogout,zshenv,zshrc}(.N)
      "$zcompdump"(.N)
      "$data"/zsh/plugins/**/*.zsh(.N)
      "$data"/git-completion/**/*.zsh(.N)
    )

    for module in $modules; do
      [[ -s $module && ( ! -s $module.zwc || $module -nt $module.zwc ) ]] && zcompile -R -- $module
    done
  } &!
}
