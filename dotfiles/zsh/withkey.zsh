# withkey: run a command with API keys from the login keychain in its environment.
#
#   withkey RESEND_API_KEY -- resend whoami     the keys you name, as before
#   withkey -- resend whoami                    pick keys from a menu first
#   withkey                                     pick, then open a shell with them
#
# Keys live in the login keychain as generic passwords with account $USER and the
# variable's name as the service. Add one with: withkey-add RESEND_API_KEY

# Lists the service names of $USER's generic passwords that look like variable
# names (CAPITALS, digits, underscores). Reads names only, never a secret.
_withkey_names() {
  setopt localoptions pipefail
  /usr/bin/security dump-keychain | awk -v user="$USER" '
    /^keychain: / { if (account == user && service ~ /^[A-Z][A-Z0-9_]*$/) print service
                    account = ""; service = "" }
    /"acct"<blob>=/ { split($0, part, "<blob>="); account = part[2]; gsub(/"/, "", account) }
    /"svce"<blob>=/ { split($0, part, "<blob>="); service = part[2]; gsub(/"/, "", service) }
    END { if (account == user && service ~ /^[A-Z][A-Z0-9_]*$/) print service }
  ' | sort -u
}

# Shows a checklist and leaves the ticked names in $reply.
#   Up/Down or k/j move, Space ticks or unticks, a ticks all, n clears,
#   Enter accepts, q or Esc quits. Draws on the terminal, not on stdout.
_withkey_pick() {
  setopt localoptions localtraps
  local -a names ticked
  local key rest i row=1 in out
  local -a from
  names=("${(@f)$(_withkey_names)}") || {
    print -u2 "withkey: could not list keychain items."
    return 1
  }
  names=(${names:#})
  if (( ${#names} == 0 )); then
    print -u2 "withkey: no keys in the keychain. Add one with: withkey-add NAME"
    return 1
  fi

  # gum (charm.sh) draws a proper menu when it is installed: brew install gum
  if (( $+commands[gum] )) && [[ -z $WITHKEY_TTY ]]; then
    reply=("${(@f)$(gum choose --no-limit --header 'Keys for this command (space ticks, enter uses)' \
      --cursor-prefix '[ ] ' --selected-prefix '[x] ' --unselected-prefix '[ ] ' "${names[@]}" </dev/tty)}")
    reply=(${reply:#})
    if (( ${#reply} == 0 )); then
      print -u2 "withkey: no key ticked."
      return 1
    fi
    return 0
  fi

  for i in {1..${#names}}; do ticked+=(0); done

  # Without -u, read -k takes keys straight from the terminal, one at a time.
  # With -u it would wait for Enter, so a file of keys is used only in tests.
  if [[ -n $WITHKEY_TTY ]]; then
    exec {in}<$WITHKEY_TTY {out}>/dev/null || return 1
    from=(-u $in)
  else
    exec {out}>/dev/tty || return 1
  fi

  _withkey_draw() {
    local i mark
    for i in {1..${#names}}; do
      (( ticked[i] )) && mark='[x]' || mark='[ ]'
      if (( i == row )); then
        printf '\r\e[2K\e[7m > %s %s \e[0m\n' $mark ${names[i]} >&$out
      else
        printf '\r\e[2K   %s %s\n' $mark ${names[i]} >&$out
      fi
    done
    printf '\r\e[2K\e[2m  ↑↓ move · space tick · a all · n none · enter use · q quit\e[0m' >&$out
  }
  _withkey_done() {
    printf '\r\e[2K\e[?25h\n' >&$out
    [[ -n $in ]] && exec {in}<&-
    exec {out}>&-
  }

  trap '_withkey_done; return 130' INT
  printf '\e[?25l' >&$out
  _withkey_draw
  while true; do
    read -s -k 1 $from key || { _withkey_done; return 1 }
    if [[ $key == $'\e' ]]; then
      rest=''
      read -s -t 0.05 -k 2 $from rest
      case $rest in
        '[A'|'OA') key=up ;;
        '[B'|'OB') key=down ;;
        '') key=quit ;;
        *) key=ignore ;;
      esac
    fi
    case $key in
      up|k) (( row > 1 )) && (( row-- )) ;;
      down|j) (( row < ${#names} )) && (( row++ )) ;;
      ' ') (( ticked[row] = 1 - ticked[row] )) ;;
      a) for i in {1..${#names}}; do ticked[i]=1; done ;;
      n) for i in {1..${#names}}; do ticked[i]=0; done ;;
      $'\n'|$'\r') break ;;
      q|quit) _withkey_done; return 1 ;;
    esac
    printf '\r\e[%dA' ${#names} >&$out
    _withkey_draw
  done
  _withkey_done

  reply=()
  for i in {1..${#names}}; do (( ticked[i] )) && reply+=("${names[i]}"); done
  if (( ${#reply} == 0 )); then
    print -u2 "withkey: no key ticked."
    return 1
  fi
}

withkey() {
  local -a names pairs reply
  local name secret
  while [[ $# -gt 0 && $1 != -- ]]; do names+=("$1"); shift; done
  [[ $1 == -- ]] && shift

  if (( ${#names} == 0 )); then
    _withkey_pick || return 1
    names=("${reply[@]}")
  fi

  for name in "${names[@]}"; do
    # macOS asks for your login password here when the item's access list
    # trusts no app (see withkey-add). Deny, and that key is not used.
    secret=$(/usr/bin/security find-generic-password -a "$USER" -s "$name" -w) || {
      print -u2 "withkey: could not read $name"
      return 1
    }
    pairs+=("$name=$secret")
  done
  secret=""

  if (( $# == 0 )); then
    print -u2 "withkey: opening a shell with ${names[*]}; type exit to leave it."
    env "${pairs[@]}" "$SHELL"
  else
    env "${pairs[@]}" "$@"
  fi
}

# Stores a key so that every read asks for your login password: the item is
# made with an empty list of trusted apps. Prompts for the value; nothing is
# echoed or saved to history. Replaces an item of the same name.
withkey-add() {
  local name=${1:?Usage: withkey-add NAME}
  if [[ ! $name =~ '^[A-Z][A-Z0-9_]*$' ]]; then
    print -u2 "withkey-add: use a variable name such as RESEND_API_KEY"
    return 1
  fi
  security delete-generic-password -a "$USER" -s "$name" >/dev/null 2>&1
  security add-generic-password -a "$USER" -s "$name" -T "" -w
}
