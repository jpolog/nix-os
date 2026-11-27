{
  config,
  lib,
  ...
}:
# Microsoft Office casks: work around Microsoft's licensing installer.
#
# Every Office app pkg (Word, Excel, PowerPoint, Outlook...) carries the same
# licensing component, com.microsoft.pkg.licensing.v3. Its postinstall wants
# to replace the launchd service com.microsoft.office.licensingV3.helper but
# cannot unregister it when an earlier Office app already did:
#
#   Licensing helper: Cannot confirm com.microsoft.office.licensingV3.helper
#   is unregistered (status 0) / Cannot stop V3; restoring the previous state
#
# so on a fresh Mac only the first Office cask installs and the rest fail
# (`brew bundle` installs them all in one go). Unregistering the helper
# before each install fixes it; the pkg registers it again.
#
# This runs right before `brew bundle` and installs, one at a time, the
# Office casks that are declared but not installed yet. Updates never go
# through here: the Office casks are `auto_updates`, so brew leaves them to
# Microsoft AutoUpdate.
let
  hb = config.homebrew;
  officeCasks = [
    "microsoft-word"
    "microsoft-excel"
    "microsoft-powerpoint"
    "microsoft-outlook"
    "microsoft-onenote"
  ];
  declared = map (c: c.name) hb.casks;
  wanted = lib.filter (c: lib.elem c declared) officeCasks;

  asUser = "sudo --user=${lib.escapeShellArg hb.user} --set-home env PATH=${hb.prefix}/bin:/usr/bin:/bin:/usr/sbin:/sbin HOMEBREW_NO_AUTO_UPDATE=1";
  helper = "system/com.microsoft.office.licensingV3.helper";
in {
  config = lib.mkIf (hb.enable && wanted != []) {
    # mkBefore (500) is nix-homebrew's prefix setup; brew bundle is at 1000
    system.activationScripts.homebrew.text = lib.mkOrder 700 ''
      if [ -x "${hb.prefix}/bin/brew" ]; then
        for cask in ${lib.escapeShellArgs wanted}; do
          if ! ${asUser} brew list --cask "$cask" >/dev/null 2>&1; then
            echo >&2 "Office: installing $cask (unregistering the licensing helper first)..."
            launchctl bootout ${helper} >/dev/null 2>&1 || true
            ${asUser} brew install --cask "$cask" \
              || echo >&2 "Office: $cask failed; brew bundle will retry"
          fi
        done
      fi
    '';
  };
}
