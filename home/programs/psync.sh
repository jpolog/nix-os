# psync: on-demand two-way sync of ~/Projects with the other machine.
# Unison over SSH does the work (it remembers the last sync, so it knows
# which side changed each file); psync finds the projects and picks them.
#
#   psync               pick projects with fzf (Tab marks several), sync them
#   psync NAME...       sync those (paths relative to ~/Projects)
#   psync -l            list projects and where they exist
#   psync -n ...        projects only, not the agent conversations
#   psync -y ...        no confirmation (conflicts are still skipped)
#
# A project is a directory with .git (or an empty .psync file) up to five
# levels below ~/Projects; nested repos go with their parent, and .nopsync
# opts one out. Claude Code and omp conversations recorded inside a project
# follow it, so `claude --resume` / omp's resume continue on the other
# machine. Never keep one conversation open on both machines at once.
# Set by the Nix wrapper: PSYNC_REMOTE (other host), PSYNC_SERVERCMD
# (unison on that host).

set -euo pipefail

remote="$PSYNC_REMOTE"
servercmd="$PSYNC_SERVERCMD"
root="Projects"
here="$(hostname -s)"
cache="${XDG_CACHE_HOME:-$HOME/.cache}/psync"
mkdir -p "$cache"

# One SSH connection, reused by the many small ssh calls. The master is
# started once, with every inherited descriptor closed: a master that kept
# some caller's pipe open (fzf's preview, a `| grep`) would hang it.
# Called once from the main code, never inside a pipeline (ssh would eat
# that pipeline's stdin). unison opens its own connection: through the
# master, the stdio it passes over would stay open after it exits.
sshopts=(-o ControlMaster=no -o "ControlPath=$cache/ssh-%C")
ensure_master() {
  ssh -n "${sshopts[@]}" -O check "$remote" </dev/null >/dev/null 2>&1 && return 0
  (
    for fd in $(seq 3 63); do eval "exec $fd>&-" 2>/dev/null || true; done
    exec ssh -o ControlMaster=yes -o "ControlPath=$cache/ssh-%C" \
      -o ControlPersist=120 -fN "$remote" </dev/null >/dev/null 2>&1
  ) || true
}
rsh() { ssh -n "${sshopts[@]}" "$remote" "$@"; }
rsh_in() { ssh "${sshopts[@]}" "$remote" "$@"; } # same, feeding stdin

# Rebuilt on each machine, or machine-specific. settings.local.json is
# Claude Code's per-machine file: headroom (ares) writes its proxy
# ANTHROPIC_BASE_URL there, which breaks Claude where no proxy runs.
# Unison's * never matches a leading dot, hence {.,..,} for headroom's
# .headroom_wrap_* files and their ..headroom_wrap_*.tmp temporaries.
ignores=()
for name in node_modules .direnv .venv venv __pycache__ .pytest_cache \
  .mypy_cache .ruff_cache .next target result 'result-*' .DS_Store \
  settings.local.json '{.,..,}headroom_wrap*' scheduled_tasks.lock; do
  ignores+=(-ignore "Name $name")
done
# Claude Code's agent worktrees: git checkouts tied to absolute paths of the
# machine that made them (broken elsewhere), often many GB
ignores+=(-ignore "Path .claude/worktrees")

# Permission bits (the executable bit of scripts and git hooks) are synced,
# owners are not (unison's defaults).
unison_run() { # local-root remote-root (relative to the remote home) [opts]
  local l="$1" r="$2"
  shift 2
  unison "$l" "ssh://$remote/$r" -servercmd "$servercmd" \
    -times -fastcheck true -log=false \
    "${ignores[@]}" "$@"
}

# Marker files under ~/Projects, as "./dir/.git" etc.
scan='cd "$HOME/Projects" 2>/dev/null || exit 0
find . -maxdepth 6 \( -name node_modules -o -name .direnv -o -name .venv \) -prune \
  -o \( -name .git -o -name .psync -o -name .nopsync \) -print 2>/dev/null'

# "<where>\t<project>", where = both | local | remote
projects() {
  {
    bash -c "$scan" | sed 's/^/L /'
    rsh_in bash -s <<<"$scan" | sed 's/^/R /'
  } | awk '
    { side = $1; p = substr($0, 3); sub(/^\.\//, "", p)
      n = split(p, a, "/"); marker = a[n]
      if (n < 2) next
      d = substr(p, 1, length(p) - length(marker) - 1)
      if (marker == ".nopsync") { no[d] = 1; next }
      seen[d] = seen[d] side }
    END { for (d in seen) if (!(d in no)) print d "\t" seen[d] }' |
    LC_ALL=C sort | awk -F'\t' '
    { for (k in keep) if (index($1, k "/") == 1) next
      keep[$1] = 1
      w = ($2 ~ /L/ && $2 ~ /R/) ? "both" : ($2 ~ /L/ ? "local" : "remote")
      print w "\t" $1 }'
}

where_of() { projects | awk -F'\t' -v p="$1" '$2 == p { print $1 }'; }

label() {
  case "$1" in
  both) echo "ambos" ;;
  local) echo "solo $here" ;;
  remote) echo "solo $remote" ;;
  esac
}

# What a sync would do, without doing it (answers "quit" at the prompt)
preview() {
  local p="$1" w
  w="$(where_of "$p")"
  case "$w" in
  local) echo "Solo en $here: se copiará entero a $remote." ;;
  remote) echo "Solo en $remote: se copiará entero a $here." ;;
  both)
    printf '\nq\n' | unison_run "$HOME/$root/$p" "$root/$p" -ui text -auto -dumbtty 2>/dev/null |
      grep -E -- '---->|<----|<-\?->|<=\?=>' |
      sed -e "s/---->/  $here → $remote /" -e "s/<----/  $remote → $here /" \
        -e "s/<-?->/  CONFLICTO /" || true
    echo "(nada en la lista = ya está al día)"
    ;;
  *) echo "No existe: $p" ;;
  esac
}

remote_home() { rsh 'printf %s "$HOME"'; }
# Claude replaces every character that is not [A-Za-z0-9] with "-", one per
# character (ó is one "-"), hence a UTF-8 locale for sed
claude_enc() { printf '%s' "$1" | LC_ALL=en_US.UTF-8 sed 's/[^A-Za-z0-9]/-/g'; }

# Conversation folders of a directory ($1, relative to home), its
# subdirectories included: "local-dir\tremote-dir" per line. Claude names
# them after the absolute path (differs per machine), omp after the path
# relative to home (the same on both).
session_pairs() {
  local rel="$1" rhome lp rp n side pre suffix
  rhome="$(remote_home)"
  lp="$(claude_enc "$HOME/$rel")"
  rp="$(claude_enc "$rhome/$rel")"
  {
    find "$HOME/.claude/projects" -mindepth 1 -maxdepth 1 -printf 'L %f\n' 2>/dev/null || true
    rsh 'ls -1 ~/.claude/projects 2>/dev/null' | sed 's/^/R /'
  } | while read -r side n; do
    if [ "$side" = L ]; then pre="$lp"; else pre="$rp"; fi
    case "$n" in "$pre" | "$pre"-*) echo "${n#"$pre"}" ;; esac
  done | sort -u | while read -r suffix; do
    printf '.claude/projects/%s\t.claude/projects/%s\n' "$lp$suffix" "$rp$suffix"
  done
  local op
  op="$(claude_enc "/$rel")"
  {
    find "$HOME/.omp/agent/sessions" -mindepth 1 -maxdepth 1 -printf '%f\n' 2>/dev/null || true
    rsh 'ls -1 ~/.omp/agent/sessions 2>/dev/null'
  } | sort -u | while IFS= read -r n; do
    case "$(claude_enc "$n")" in "$op" | "$op"-*)
      printf '.omp/agent/sessions/%s\t.omp/agent/sessions/%s\n' "$n" "$n" ;;
    esac
  done
}

# Git guard. Unison copies .git file by file, which is right while only one
# machine moved the branch (the other just catches up). If both committed,
# copying would drop one side's commits: fetch the other side's branch,
# merge it here with git, then make the other side's .git match this one.
# Returns 0 to go on (sets git_prefer_local after a merge), 1 to stop.
git_guard() {
  local p="$1" dir="$HOME/$root/$1" rdir="\$HOME/$root/$1" lh rh lb rb ans
  git_prefer_local=0
  [ -d "$dir/.git" ] || return 0
  lh=$(git -C "$dir" rev-parse -q --verify HEAD 2>/dev/null) || return 0
  rh=$(rsh "git -C \"$rdir\" rev-parse -q --verify HEAD 2>/dev/null") || return 0
  [ "$lh" = "$rh" ] && return 0
  # One side is simply ahead: the file sync carries it over
  if git -C "$dir" cat-file -e "$rh^{commit}" 2>/dev/null &&
    git -C "$dir" merge-base --is-ancestor "$rh" "$lh"; then return 0; fi
  if rsh "git -C \"$rdir\" cat-file -e $lh^{commit} 2>/dev/null &&
    git -C \"$rdir\" merge-base --is-ancestor $lh $rh"; then return 0; fi
  lb=$(git -C "$dir" symbolic-ref -q --short HEAD) || lb=
  rb=$(rsh "git -C \"$rdir\" symbolic-ref -q --short HEAD") || rb=
  if [ -z "$lb" ] || [ "$lb" != "$rb" ]; then
    echo "psync: $p está en '$lb' aquí y en '$rb' en $remote; pon la misma rama en los dos y repite" >&2
    return 1
  fi
  git -C "$dir" fetch -q "ssh://$remote/~/$root/$p" "$rb:refs/remotes/$remote/$rb" || return 1
  echo "   la rama $lb ha avanzado en los dos equipos"
  echo "   solo aquí ($here):"
  git -C "$dir" log --oneline "$remote/$rb..$lb" | sed 's/^/     /'
  echo "   solo en $remote:"
  git -C "$dir" log --oneline "$lb..$remote/$rb" | sed 's/^/     /'
  if [ "$yes" != 1 ]; then
    printf '   ¿fusionarlas aquí con git merge? [S/n] '
    read -r ans </dev/tty || ans=n
    case "$ans" in [nN]*) echo "psync: $p sin sincronizar" >&2; return 1 ;; esac
  fi
  if git -C "$dir" merge --no-edit "$remote/$rb" >/dev/null; then
    echo "   fusionado: $(git -C "$dir" log --oneline -1)"
    git_prefer_local=1
    return 0
  fi
  git -C "$dir" merge --abort 2>/dev/null || true
  echo "psync: $p: la fusión tiene conflictos; resuélvela con 'git merge $remote/$rb' y repite" >&2
  return 1
}

sync_one() {
  local p="$1" w l r rc=0
  w="$(where_of "$p")"
  [ -n "$w" ] || {
    echo "psync: no existe $p" >&2
    return 1
  }
  echo "━━ $p ($(label "$w"))"
  # Unison needs the parent of each root
  mkdir -p "$(dirname "$HOME/$root/$p")"
  rsh "mkdir -p \"\$HOME/$root/$(dirname "$p")\""
  if [ "$w" = both ]; then
    git_guard "$p" || return 1
    # After a merge here, .git on this side is the truth
    if [ "$git_prefer_local" = 1 ]; then
      unison_run "$HOME/$root/$p" "$root/$p" -batch -path .git -prefer "$HOME/$root/$p" >/dev/null || true
    fi
  fi
  # unison exits 1 when it skipped something (conflicts), 2 on some failed
  # files, 3 when it could not sync at all; only the last stops here
  if [ "$yes" = 1 ] || [ "$w" != both ]; then
    unison_run "$HOME/$root/$p" "$root/$p" -batch || rc=$?
  else
    unison_run "$HOME/$root/$p" "$root/$p" -ui text -auto || rc=$?
  fi
  if [ "$rc" -ge 3 ]; then
    echo "psync: $p no se ha sincronizado; las conversaciones tampoco" >&2
    return 1
  fi
  [ "$sessions" = 1 ] || return 0
  sync_sessions "$root/$p"
}

sync_sessions() { # directory relative to home
  local l r
  session_pairs "$1" | while IFS=$'\t' read -r l r; do
    mkdir -p "$HOME/$l"
    rsh "mkdir -p \"\$HOME/$r\""
    echo "   conversaciones: ${l##*/}"
    unison_run "$HOME/$l" "$r" -batch -terse </dev/null || true
  done
}

# Folders under ~/Vault (outside ~/Projects: Syncthing moves their files)
# whose own conversations exist on either machine, relative to home
conversation_dirs() {
  local rhome names
  rhome="$(remote_home)"
  names="$(
    {
      find "$HOME/.claude/projects" "$HOME/.omp/agent/sessions" -mindepth 1 -maxdepth 1 -printf '%f\n' 2>/dev/null || true
      rsh 'ls -1 ~/.claude/projects ~/.omp/agent/sessions 2>/dev/null'
    } | sort -u
  )"
  find "$HOME/Vault" -maxdepth 4 -type d \( -name '.*' -prune -o -print \) 2>/dev/null |
    while IFS= read -r d; do
      rel="${d#"$HOME"/}"
      for n in "$(claude_enc "$HOME/$rel")" "$(claude_enc "$rhome/$rel")" "-${rel//\//-}"; do
        if printf '%s\n' "$names" | grep -qxF -- "$n"; then echo "$rel"; break; fi
      done
    done
}

conversations() { # [PATH...], absolute or relative to home; none = pick
  local p
  if [ $# -eq 0 ]; then
    mapfile -t args < <(conversation_dirs | fzf --multi --reverse --height 85% \
      --prompt "conversaciones $here ⇄ $remote> " --header 'Tab: marcar · Enter: sincronizar')
    [ ${#args[@]} -gt 0 ] || exit 0
    set -- "${args[@]}"
  fi
  for p in "$@"; do
    p="${p%/}"
    p="${p#"$HOME"/}"
    echo "━━ $p"
    sync_sessions "$p"
  done
}

pick() {
  local self
  self="$(command -v psync || echo "$0")"
  projects | while IFS=$'\t' read -r w p; do
    printf '%-14s\t%s\n' "$(label "$w")" "$p"
  done | fzf --multi --reverse --height 85% --delimiter '\t' --nth 2 \
    --prompt "psync $here ⇄ $remote> " \
    --header 'Tab: marcar · Enter: sincronizar · vista: qué cambiaría' \
    --preview "$self --preview {2}" --preview-window 'right,55%,wrap' |
    cut -f2
}

sessions=1
yes=0
pick_always=0
mode=sync
args=()
while [ $# -gt 0 ]; do
  case "$1" in
  -l | --list) mode=list ;;
  -c | --conversations) mode=conversations ;;
  -n | --no-sessions) sessions=0 ;;
  -y | --yes) yes=1 ;;
  -p | --pick) pick_always=1 ;;
  --preview)
    mode=preview
    shift
    args+=("${1:-}")
    ;;
  -h | --help)
    cat <<EOF
psync: sincroniza ~/$root con $remote cuando tú quieras (Unison por SSH)

  psync             dentro de un proyecto: ese; fuera: elegir con fzf (Tab marca varios)
  psync -p          elegir con fzf aunque estés dentro de un proyecto
  psync NOMBRE...   sincronizar esos (rutas relativas a ~/$root)
  psync -l          listar proyectos y dónde existen
  psync -n ...      solo los proyectos, sin las conversaciones de Claude/omp
  psync -c [RUTA]   solo las conversaciones de una carpeta fuera de ~/Projects
                    (p. ej. del Vault, cuyos archivos ya mueve Syncthing);
                    sin RUTA, elige con fzf entre las que tienen conversaciones
  psync -y ...      sin confirmar (los conflictos se saltan igualmente)

Proyecto = carpeta con .git (o un .psync vacío); .nopsync la excluye.
Si la rama de git avanzó en los dos equipos, psync trae los commits del otro
y propone fusionarlos con git antes de copiar nada.
No tengas la misma conversación abierta en los dos equipos a la vez.
EOF
    exit 0
    ;;
  *) args+=("$1") ;;
  esac
  shift
done

ensure_master
if [ "$mode" != list ] && ! rsh "test -x '$servercmd'"; then
  echo "psync: $remote no tiene unison en $servercmd" >&2
  echo "  aplica allí la config con psync activado (nos) y vuelve a probar" >&2
  exit 1
fi
case "$mode" in
list)
  projects | while IFS=$'\t' read -r w p; do printf '%-14s %s\n' "$(label "$w")" "$p"; done
  ;;
preview) preview "${args[0]}" ;;
conversations) conversations "${args[@]}" ;;
sync)
  # Inside a project: that project, no picker
  if [ ${#args[@]} -eq 0 ] && [ "$pick_always" = 0 ]; then
    here_rel="${PWD#"$HOME/$root"/}"
    if [ "$here_rel" != "$PWD" ]; then
      while IFS=$'\t' read -r _ p; do
        case "$here_rel/" in "$p"/*) args=("$p"); break ;; esac
      done < <(projects)
    fi
  fi
  if [ ${#args[@]} -eq 0 ]; then
    mapfile -t args < <(pick)
    [ ${#args[@]} -gt 0 ] || exit 0
  fi
  for p in "${args[@]}"; do sync_one "${p%/}"; done
  ;;
esac
