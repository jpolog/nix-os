{ config, pkgs, lib, ... }:

with lib;

{
  config = mkIf (config.home.profiles.desktop.enable && config.home.profiles.desktop.powerUserTools.enable) {
    programs.kitty = {
      enable = true;
      
      # Font configuration
      font = {
        name = "JetBrains Mono";
        size = 12;
      };
      
      settings = {
        # Window settings
        background_opacity = "0.9";
        window_padding_width = 8;
        
        # Cursor
        cursor_shape = "beam";
        cursor_blink_interval = 0;
        
        # Performance
        repaint_delay = 10;
        input_delay = 3;
        sync_to_monitor = "yes";

        # To allow reload by noctalia
        allow_remote_control = "yes";
      };
      
      # Colors come from Noctalia's "kitty" template, which renders
      # $XDG_CONFIG_HOME/kitty/themes/noctalia.conf and then reloads kitty.
      # Keep this include byte-identical to the line Noctalia's apply.sh looks
      # for ("include themes/noctalia.conf"), otherwise it tries to append its
      # own copy and fails against Home Manager's read-only kitty.conf.
      extraConfig = ''
        include themes/noctalia.conf
      '';
    };
  };
}

