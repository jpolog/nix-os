# Headroom is enabled for new CLI sessions unless this shared marker exists.
_headroom_disabled_file() {
  print -r -- "${XDG_STATE_HOME:-$HOME/.local/state}/headroom/disabled"
}

_headroom_ready() {
  if (( ! $+commands[headroom] )); then
    print -u2 -- 'Headroom is not installed. Run: uv tool install --python 3.13 "headroom-ai[proxy,code]"'
    return 1
  fi
}

_headroom_wrap_or_run() {
  local tool=$1
  shift
  if [[ -e "$(_headroom_disabled_file)" ]]; then
    command "$tool" "$@"
    return $?
  fi
  _headroom_ready || return 1
  # uv's standalone Python has no NixOS CA file compiled in. Export the
  # system bundle so Headroom's upstream Codex WebSocket can verify ChatGPT.
  local -x SSL_CERT_FILE="${SSL_CERT_FILE:-/etc/ssl/certs/ca-certificates.crt}"
  local -x NIX_SSL_CERT_FILE="${NIX_SSL_CERT_FILE:-$SSL_CERT_FILE}"
  case "$tool" in
    codex|claude)
      command headroom wrap "$tool" --code-memory none -- "$@"
      ;;
    copilot)
      command headroom wrap copilot --native -- "$@"
      ;;
    *)
      command headroom wrap "$tool" -- "$@"
      ;;
  esac
}

headroom-status() {
  if [[ -e "$(_headroom_disabled_file)" ]]; then
    print 'Headroom: off for new CLI sessions'
  else
    print 'Headroom: on for new CLI sessions'
  fi
}

headroom-off() {
  _headroom_ready || return 1
  # These integrations can leave provider or MCP settings after a session.
  # Keep any proxy used by sessions already running.
  local tool
  for tool in omp codex opencode; do
    command headroom unwrap "$tool" --no-stop-proxy || return 1
  done
  local disabled_file=$(_headroom_disabled_file)
  command mkdir -p -- "${disabled_file:h}" || return 1
  : >| "$disabled_file" || return 1
  headroom-status
}

headroom-on() {
  _headroom_ready || return 1
  command rm -f -- "$(_headroom_disabled_file)" || return 1
  headroom-status
}

codex() { _headroom_wrap_or_run codex "$@"; }
omp() { _headroom_wrap_or_run omp "$@"; }
claude() { _headroom_wrap_or_run claude "$@"; }
copilot() { _headroom_wrap_or_run copilot "$@"; }
opencode() { _headroom_wrap_or_run opencode "$@"; }
