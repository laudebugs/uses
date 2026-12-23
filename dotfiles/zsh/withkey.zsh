# withkey: run a command with API keys from the login keychain in its environment.
#
#   withkey RESEND_API_KEY -- resend whoami     the keys you name
#   withkey -- resend whoami                    pick keys from a menu first
#   withkey                                     pick, then open a shell with them
#
# Keys live in the login keychain as generic passwords with account $USER and the
# variable's name as the service. Add one with: withkey-add RESEND_API_KEY

# Prints the path to the user's login keychain so every operation uses the same one.
_withkey_keychain() {
  emulate -L zsh
  local kc
  kc=$(/usr/bin/security login-keychain) || return 1
  # Output looks like:     "/Users/name/Library/Keychains/login.keychain-db"
  kc=${kc#"${kc%%[![:space:]]*}"}
  kc=${kc%"${kc##*[![:space:]]}"}
  kc=${kc#\"}
  kc=${kc%\"}
  [[ -n $kc && -r $kc ]] || return 1
  print -r -- "$kc"
}

# Lists the service names of $USER's generic passwords in the login keychain that
# look like variable names (CAPITALS, digits, underscores). Reads names only.
_withkey_names() {
  emulate -L zsh
  setopt pipefail
  local keychain user
  keychain=$(_withkey_keychain) || return 1
  [[ -r $keychain ]] || return 1
  user=${USER:-$(/usr/bin/id -un)}
  /usr/bin/security dump-keychain "$keychain" | /usr/bin/awk -v user="$user" '
    function emit() {
      if (cls == "genp" && account == user && service ~ /^[A-Z][A-Z0-9_]*$/) print service
    }
    /^keychain: / { emit(); cls = ""; account = ""; service = "" }
    /^class: / { cls = $2; gsub(/"/, "", cls) }
    /"acct"<blob>=/ { split($0, part, "<blob>="); account = part[2]; gsub(/"/, "", account) }
    /"svce"<blob>=/ { split($0, part, "<blob>="); service = part[2]; gsub(/"/, "", service) }
    END { emit() }
  ' | /usr/bin/sort -u
}

# Shows a checklist and leaves the ticked names in $reply.
#   Up/Down or k/j move, Space ticks or unticks, a ticks all, n clears,
#   Enter accepts, q or Esc quits. Draws on the terminal, not on stdout.
_withkey_pick() {
  emulate -L zsh
  setopt localtraps
  local -a names ticked
  local key rest i row=1 in="" out="" picked raw_names
  local -i gum_status=0
  raw_names=$(_withkey_names) || {
    print -u2 "withkey: could not list keychain items."
    return 1
  }
  names=("${(@f)raw_names}")
  names=(${names:#})
  if (( ${#names} == 0 )); then
    print -u2 "withkey: no keys in the keychain. Add one with: withkey-add NAME"
    return 1
  fi

  # gum (charm.sh) draws a proper menu when it is installed: brew install gum
  if (( $+commands[gum] )) && [[ -z ${WITHKEY_TTY:-} ]]; then
    picked=$(gum choose --no-limit --header 'Keys for this command (space ticks, enter uses)' \
      --cursor-prefix '[ ] ' --selected-prefix '[x] ' --unselected-prefix '[ ] ' "${names[@]}" </dev/tty)
    gum_status=$?
    if (( gum_status != 0 )); then
      return $gum_status
    fi
    reply=("${(@f)picked}")
    reply=(${reply:#})
    if (( ${#reply} == 0 )); then
      print -u2 "withkey: no key ticked."
      return 1
    fi
    return 0
  fi

  for i in {1..${#names}}; do ticked+=(0); done

  # Without -u, read -k puts fd 0 in single-key mode when connected to /dev/tty;
  # redirecting <&$in keeps any piped stdin intact for the command to run.
  # With -u, read -k reads bytes from a regular file (used only in tests).
  if [[ -n ${WITHKEY_TTY:-} ]]; then
    exec {in}<$WITHKEY_TTY {out}>/dev/null || return 1
  else
    exec {in}</dev/tty {out}>/dev/tty || return 1
  fi

  _withkey_draw() {
    local i mark
    for i in {1..${#names}}; do
      (( ticked[i] )) && mark='[x]' || mark='[ ]'
      if (( i == row )); then
        printf '\r\e[2K\e[7m > %s %s \e[0m\n' "$mark" "${names[i]}" >&$out
      else
        printf '\r\e[2K   %s %s\n' "$mark" "${names[i]}" >&$out
      fi
    done
    printf '\r\e[2K\e[2m  ↑↓ move · space tick · a all · n none · enter use · q quit\e[0m' >&$out
  }
  _withkey_done() {
    if [[ -n $out ]]; then
      printf '\r\e[2K\e[?25h\n' >&$out
      exec {out}>&-
      out=""
    fi
    if [[ -n $in ]]; then
      exec {in}<&-
      in=""
    fi
  }
  _withkey_read() {
    if [[ -n ${WITHKEY_TTY:-} ]]; then
      read -u $in "$@"
    else
      read "$@" <&$in
    fi
  }

  trap '_withkey_done; return 130' INT
  {
    printf '\e[?25l' >&$out
    _withkey_draw
    while true; do
      _withkey_read -s -k 1 key || return 1
      if [[ $key == $'\e' ]]; then
        rest=''
        _withkey_read -s -t 0.05 -k 2 rest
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
        q|quit) return 1 ;;
      esac
      printf '\r\e[%dA' ${#names} >&$out
      _withkey_draw
    done
  } always {
    _withkey_done
    unfunction _withkey_draw _withkey_done _withkey_read 2>/dev/null
  }

  reply=()
  for i in {1..${#names}}; do (( ticked[i] )) && reply+=("${names[i]}"); done
  if (( ${#reply} == 0 )); then
    print -u2 "withkey: no key ticked."
    return 1
  fi
}

withkey() {
  emulate -L zsh
  local -a names secrets reply
  local name secret keychain user
  local -i i rc=0
  while [[ $# -gt 0 && $1 != -- ]]; do names+=("$1"); shift; done
  [[ ${1:-} == -- ]] && shift

  if (( ${#names} == 0 )); then
    _withkey_pick || return $?
    names=("${reply[@]}")
  else
    for name in "${names[@]}"; do
      if [[ ! $name =~ '^[A-Z][A-Z0-9_]*$' ]]; then
        print -u2 "withkey: invalid key name '$name' (expected e.g. RESEND_API_KEY; put -- before the command)"
        return 1
      fi
    done
    names=(${(u)names})
  fi

  keychain=$(_withkey_keychain) || {
    print -u2 "withkey: could not find the login keychain."
    return 1
  }
  user=${USER:-$(/usr/bin/id -un)}

  {
    for name in "${names[@]}"; do
      # macOS asks for your login password here when the item's access list
      # trusts no app (see withkey-add). Deny, and that key is not used.
      secret=$(/usr/bin/security find-generic-password -a "$user" -s "$name" -w "$keychain") || {
        print -u2 "withkey: could not read $name"
        return 1
      }
      secrets+=("$secret")
    done
    secret=""

    if (( $# == 0 )); then
      print -u2 "withkey: opening a shell with ${names[*]}; type exit to leave it."
    fi

    # Export via shell builtins inside a subshell so secrets never appear in
    # an external command's argv (unlike `env KEY=SECRET ...`).
    (
      for (( i = 1; i <= ${#names}; i++ )); do
        export -- "${names[i]}=${secrets[i]}"
      done
      secrets=()
      if (( $# == 0 )); then
        "${SHELL:-/bin/zsh}"
      else
        "$@"
      fi
    )
    rc=$?
  } always {
    secret=""
    secrets=()
  }
  return $rc
}

# Stores a key in the login keychain so that every read asks for your login
# password: the item is made with an empty list of trusted apps (-T ""). Prompts
# for the value and a confirmation before touching the keychain, so cancelling
# never deletes an existing key. Nothing is echoed, saved to history, or passed
# in process arguments.
withkey-add() {
  emulate -L zsh
  setopt no_multibyte
  local name=${1:?Usage: withkey-add NAME}
  if [[ ! $name =~ '^[A-Z][A-Z0-9_]*$' ]]; then
    print -u2 "withkey-add: use a variable name such as RESEND_API_KEY"
    return 1
  fi

  local keychain user
  keychain=$(_withkey_keychain) || {
    print -u2 "withkey-add: could not find the login keychain."
    return 1
  }
  user=${USER:-$(/usr/bin/id -un)}

  local secret="" confirm="" hex="" ch="" cmd="" esc_user esc_kc
  local -i i rc=0
  {
    IFS= read -rs "secret?Value for $name: " </dev/tty || return 1
    print -u2 ""
    if [[ -z $secret ]]; then
      print -u2 "withkey-add: empty value; nothing changed."
      return 1
    fi
    IFS= read -rs "confirm?Confirm $name: " </dev/tty || return 1
    print -u2 ""
    if [[ $secret != $confirm ]]; then
      print -u2 "withkey-add: values did not match; nothing changed."
      return 1
    fi
    confirm=""

    # Encode as hex and pipe over stdin via builtin `print` to `security -i`,
    # keeping the secret out of process arguments and off disk.
    for (( i = 1; i <= ${#secret}; i++ )); do
      printf -v ch '%02x' "'${secret[i]}"
      hex+=$ch
    done
    secret=""

    esc_user=${user//\\/\\\\}
    esc_user=${esc_user//\"/\\\"}
    esc_kc=${keychain//\\/\\\\}
    esc_kc=${esc_kc//\"/\\\"}
    cmd="add-generic-password -a \"$esc_user\" -s \"$name\" -T \"\" -X $hex \"$esc_kc\""
    hex=""

    print -r -- "$cmd" | /usr/bin/security -i >/dev/null 2>&1
    rc=$?
    if (( rc == 45 )); then
      # Item already exists: delete and re-add only after we already have the
      # confirmed replacement, ensuring the new item still has an empty ACL (-T "").
      /usr/bin/security delete-generic-password -a "$user" -s "$name" "$keychain" >/dev/null 2>&1 || {
        print -u2 "withkey-add: could not replace existing $name."
        return 1
      }
      print -r -- "$cmd" | /usr/bin/security -i >/dev/null 2>&1
      rc=$?
    fi
    cmd=""
    if (( rc != 0 )); then
      print -u2 "withkey-add: could not store $name (exit $rc)."
      return $rc
    fi
  } always {
    secret=""
    confirm=""
    hex=""
    ch=""
    cmd=""
  }
}
