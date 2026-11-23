{
  config,
  pkgs,
  lib,
  ...
}:
with lib; {
  options.programs.warpd = {
    enable = mkOption {
      type = types.bool;
      default = config.home.profiles.desktop.enable && config.home.profiles.desktop.environment == "hyprland";
      description = "Enable warpd modal keyboard-driven mouse manipulation";
    };
  };

  config = mkIf config.programs.warpd.enable {
    home.packages = [pkgs.warpd];

    xdg.configFile."warpd/config".text = ''
      # Use warpd defaults, with arrow-key alternatives for KMonad's Caps layer.
      left: h Left
      down: j Down
      up: k Up
      right: l Right
    '';
  };
}
