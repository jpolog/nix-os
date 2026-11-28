{
  config,
  lib,
  pkgs,
  ...
}:
# kanata on NixOS hosts: the layout shared with athena
# (modules/keyboard/kanata-layout.nix), one instance per keyboard.
#
# Like the KMonad setup it replaces: udev starts kanata-auto@eventN for
# every keyboard as it appears (built-in, USB, receiver, Bluetooth, after
# suspend/replug) and the instance stops when the device goes away. The
# Moonlight passthrough keyboard gets its own instance without the Alt/Win
# swap (the remote client's Win/Cmd key is already Super).
let
  cfg = config.modules.services.kanata;
  kanata = lib.getExe pkgs.kanata;
  mkConfig = import ../keyboard/kanata-layout.nix;

  mkStart = name: swapAltWin: let
    template = pkgs.writeText "kanata-${name}.kbd" (mkConfig {
      inherit swapAltWin;
      defcfg = ''
        linux-dev @DEVICE@
        linux-output-device-name "kanata ${name} @NAME@"
      '';
    });
  in
    pkgs.writeShellScript "kanata-${name}-start" ''
      set -eu
      ${pkgs.gnused}/bin/sed -e "s|@DEVICE@|/dev/input/$1|g" -e "s|@NAME@|$1|g" \
        ${template} > "$RUNTIME_DIRECTORY/config.kbd"
      exec ${kanata} --nodelay --cfg "$RUNTIME_DIRECTORY/config.kbd"
    '';

  mkUnit = name: swapAltWin: {
    description = "kanata (${name}) for /dev/input/%i";
    bindsTo = ["dev-input-%i.device"];
    after = ["dev-input-%i.device"];
    serviceConfig =
      hardening
      // {
        ExecStart = "${mkStart name swapAltWin} %i";
        RuntimeDirectory = "kanata-${name}-%i";
        Restart = "on-failure";
        RestartSec = 1;
      };
  };

  # Never grab kanata's own virtual outputs (or the old KMonad ones)
  excludes = ["kanata*" "*KMonad*"] ++ cfg.excludeNames ++ lib.optional (cfg.moonlight.name != null) cfg.moonlight.name;
  excludeRules =
    lib.concatMapStringsSep "\n"
    (n: ''ATTRS{name}=="${n}", GOTO="kanata_auto_end"'')
    excludes;

  hardening = {
    Nice = -20;
    DynamicUser = true;
    SupplementaryGroups = [config.users.groups.input.name config.users.groups.uinput.name];
    DeviceAllow = ["/dev/uinput w" "char-input r"];
    DevicePolicy = "closed";
    CapabilityBoundingSet = [""];
    PrivateNetwork = true;
    ProtectHome = true;
    NoNewPrivileges = true;
  };
in {
  options.modules.services.kanata = {
    enable = lib.mkEnableOption "kanata on every keyboard (udev-driven)";
    swapAltWin = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Physical Alt sends Super and Win sends Alt (Super next to the space bar).";
    };
    excludeNames = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      description = "Extra udev name globs (ATTRS{name}) that must not be grabbed.";
    };
    moonlight.name = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "Keyboard passthrough";
      description = "udev name of the Moonlight passthrough keyboard, remapped without the Alt/Win swap.";
    };
  };

  config = lib.mkIf cfg.enable (lib.mkMerge [
    {
      hardware.uinput.enable = true;
      environment.systemPackages = [pkgs.kanata];

      services.udev.extraRules = ''
        ACTION=="remove", GOTO="kanata_auto_end"
        SUBSYSTEM!="input", GOTO="kanata_auto_end"
        KERNEL!="event*", GOTO="kanata_auto_end"
        ENV{ID_INPUT_KEYBOARD}!="1", GOTO="kanata_auto_end"
        ENV{ID_INPUT_MOUSE}=="1", GOTO="kanata_auto_end"
        ENV{ID_INPUT_TOUCHPAD}=="1", GOTO="kanata_auto_end"
        ENV{ID_INPUT_POINTINGSTICK}=="1", GOTO="kanata_auto_end"
        ${excludeRules}
        TAG+="systemd", ENV{SYSTEMD_WANTS}+="kanata-auto@%k.service"
        LABEL="kanata_auto_end"
      '';

      systemd.services."kanata-auto@" = mkUnit "auto" cfg.swapAltWin;
    }

    (lib.mkIf (cfg.moonlight.name != null) {
      services.udev.extraRules = ''
        ACTION!="remove", SUBSYSTEM=="input", KERNEL=="event*", ATTRS{name}=="${cfg.moonlight.name}", TAG+="systemd", ENV{SYSTEMD_WANTS}+="kanata-moonlight@%k.service"
      '';
      systemd.services."kanata-moonlight@" = mkUnit "moonlight" false;
    })
  ]);
}
