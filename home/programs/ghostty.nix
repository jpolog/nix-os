{
  config,
  lib,
  pkgs,
  ...
}:
# Ghostty: one config for every host. Enable per host with
# `programs.ghostty.enable = true;`; everything below only fills in defaults.
#
# On macOS the app comes from the Homebrew cask (modules/darwin): a signed
# bundle at a stable /Applications path, so macOS privacy permissions survive
# updates. Home Manager then only writes ~/.config/ghostty/config, which
# Ghostty reads on both platforms.
let
  isDarwin = pkgs.stdenv.hostPlatform.isDarwin;
  cfg = config.programs.ghostty;
in {
  options.programs.ghostty.catppuccin = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = "Catppuccin Mocha colours; false keeps Ghostty's built-in palette.";
  };

  config = lib.mkIf cfg.enable {
    programs.ghostty = {
      package = lib.mkDefault (
        if isDarwin
        then null
        else pkgs.ghostty
      );
      # Ghostty injects its own shell integration; HM's needs the package.
      enableZshIntegration = lib.mkDefault (!isDarwin);

      settings =
        {
          # Same look as kitty on ares
          font-family = "JetBrainsMono Nerd Font";
          font-size = lib.mkDefault (
            if isDarwin
            then 14 # macOS points render smaller than Linux ones
            else 12
          );
          background-opacity = 0.9;
          window-padding-x = 8;
          window-padding-y = 8;
          cursor-style = "bar";
          cursor-style-blink = false;

          mouse-hide-while-typing = true;
          confirm-close-surface = false;
          copy-on-select = "clipboard";
          shell-integration-features = "no-cursor,sudo,title";
        }
        // lib.optionalAttrs cfg.catppuccin {
          theme = "Catppuccin Mocha";
        }
        // lib.optionalAttrs isDarwin {
          # Left Option = Alt (LazyVim <A-j>/<A-k>, and the `l`/`s` home-row
          # holds); right Option still types special characters.
          macos-option-as-alt = "left";
          # Each AeroSpace Cmd+Return starts its own instance; let it exit
          # with its last window instead of lingering in the Dock.
          quit-after-last-window-closed = true;
          # No title bar, traffic lights or tab bar: AeroSpace places the
          # windows and tmux does the tabs. Back to "tabs" to see them again.
          macos-titlebar-style = "hidden";
          # New windows start in ~, not in the last window's directory
          working-directory = "home";
          window-inherit-working-directory = false;
          # Cmd+Shift+O toggles full opacity (also in the command palette,
          # Cmd+Shift+P: "Toggle Background Opacity")
          # Ctrl+=/- = text size, as on ares (Cmd+=/- resize AeroSpace windows)
          keybind = [
            "super+shift+o=toggle_background_opacity"
            "ctrl+equal=increase_font_size:1"
            "ctrl+minus=decrease_font_size:1"
          ];
          # New windows fill the screen (maximized, not a full-screen Space)
          maximize = true;
        };
    };
  };
}
