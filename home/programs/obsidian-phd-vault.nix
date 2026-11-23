{
  lib,
  pkgs,
  ...
}: let
  asset = url: hash: pkgs.fetchurl {inherit url hash;};
  kanban = "https://github.com/community-archive/obsidian-kanban/releases/download/2.0.51";
  iconize = "https://github.com/FlorianWoelki/obsidian-iconize/releases/download/2.14.7";
  atPeople = "https://github.com/backmind/obsidian-at-people/releases/download/1.8.1";
  vault = "/home/jpolo/Vault/phd/.obsidian/plugins";
in {
  # Install plugin code declaratively while keeping each plugin's data.json writable.
  home.activation.obsidianPhdPlugins = lib.hm.dag.entryAfter ["writeBoundary"] ''
    install -Dm644 ${asset "${kanban}/main.js" "sha256-p+O9TPJfm39TqEHETOmQ2w7195VOvKsXrm3KgDEMOaw="} "${vault}/obsidian-kanban/main.js"
    install -Dm644 ${asset "${kanban}/manifest.json" "sha256-JJdnhwl+rUZ5aeAUo1ZU56gOTbSal3aJpIr636FeGFQ="} "${vault}/obsidian-kanban/manifest.json"
    install -Dm644 ${asset "${kanban}/styles.css" "sha256-7PbdMfFyfEQczm9UeUsNORbc//yH+he4VceboEqF2ac="} "${vault}/obsidian-kanban/styles.css"
    install -Dm644 ${asset "${iconize}/main.js" "sha256-raCwCXBlVsmBAflTpqh/XK/TABCF31k9O+KO7uohggE="} "${vault}/obsidian-icon-folder/main.js"
    install -Dm644 ${asset "${iconize}/manifest.json" "sha256-9SShjWnpkKJEFzo1lWgcOaILy8ncGLWa9R5FZg/vXKI="} "${vault}/obsidian-icon-folder/manifest.json"
    install -Dm644 ${asset "${iconize}/styles.css" "sha256-Vv/rg0n0r5fauKFPytywAZ07N7EW16NKoh6VjphFWok="} "${vault}/obsidian-icon-folder/styles.css"
    install -Dm644 ${asset "${atPeople}/main.js" "sha256-WZ30a91VzxxNvkgHfUbWpD92uERkiGf8Y8MzYHu3GDY="} "${vault}/at-people/main.js"
    install -Dm644 ${asset "${atPeople}/manifest.json" "sha256-vE1jRlQebQUEakW5+ObnODmrmbZ83NxhPiw34q519Ro="} "${vault}/at-people/manifest.json"
    install -Dm644 ${asset "${atPeople}/styles.css" "sha256-KxZ0glNdkRG3X/FSk70jJkOfGB6myuH0/jwqomEjG0U="} "${vault}/at-people/styles.css"

    # Ensure Dataview default date formats are dd/MM/yyyy
    DATAVIEW_FILE="${vault}/dataview/data.json"
    if [ -f "$DATAVIEW_FILE" ]; then
      ${pkgs.jq}/bin/jq '.defaultDateFormat = "dd/MM/yyyy" | .defaultDateTimeFormat = "dd/MM/yyyy HH:mm"' "$DATAVIEW_FILE" > "$DATAVIEW_FILE.tmp" && mv "$DATAVIEW_FILE.tmp" "$DATAVIEW_FILE"
      chown jpolo:users "$DATAVIEW_FILE" || true
    fi

    # Ensure Kanban display date format is DD/MM/YYYY
    KANBAN_FILE="${vault}/obsidian-kanban/data.json"
    if [ -f "$KANBAN_FILE" ]; then
      ${pkgs.jq}/bin/jq '.["date-display-format"] = "DD/MM/YYYY" | .["archive-date-format"] = "DD/MM/YYYY HH:mm"' "$KANBAN_FILE" > "$KANBAN_FILE.tmp" && mv "$KANBAN_FILE.tmp" "$KANBAN_FILE"
      chown jpolo:users "$KANBAN_FILE" || true
    fi

    # Ensure Templater associates 10_Projects with Project Dashboard template
    TEMPLATER_FILE="${vault}/templater-obsidian/data.json"
    if [ -f "$TEMPLATER_FILE" ]; then
      ${pkgs.jq}/bin/jq '
        if (.folder_templates | map(select(.folder == "10_Projects")) | length) == 0 then
          .folder_templates += [{"folder": "10_Projects", "template": "99_System/Templates/Project Dashboard.md"}]
        else
          .
        end
      ' "$TEMPLATER_FILE" > "$TEMPLATER_FILE.tmp" && mv "$TEMPLATER_FILE.tmp" "$TEMPLATER_FILE"
      chown jpolo:users "$TEMPLATER_FILE" || true
    fi
  '';
}
