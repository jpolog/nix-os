# ws-overview: every window on every AeroSpace workspace in one fzf list
# (focused workspace marked), Enter jumps to it. Bound to Cmd+Esc; runs in
# the floating terminal and closes with it.

aerospace=/run/current-system/sw/bin/aerospace
tab="$(printf '\t')"
focused="$("$aerospace" list-workspaces --focused)"

# Sort key first (workspace 1..9, 0 as 10, named ones last), then the line
# shown, then the window id fzf hands back
id=$(
  "$aerospace" list-windows --all \
    --format "%{workspace}${tab}%{monitor-name}${tab}%{app-name}${tab}%{window-title}${tab}%{window-id}" |
    awk -F'\t' -v f="$focused" '$4 != "floating-term" {
      key = ($1 ~ /^[0-9]+$/) ? sprintf("%03d", ($1 == "0") ? 10 : $1) : "zzz" $1
      printf "%s\t%s %-3s %-12.12s  %-16.16s %s\t%s\n", key, ($1 == f) ? "●" : " ", $1, $2, $3, $4, $5
    }' |
    sort -t "$tab" -k1,1 -s | cut -f2- |
    fzf --delimiter '\t' --with-nth 1 --reverse --no-info \
      --prompt 'ventana> ' \
      --header "● = escritorio actual ($focused) · Intro: ir · Esc: salir" |
    cut -f2
) || exit 0

[ -n "$id" ] && exec "$aerospace" focus --window-id "$id"
