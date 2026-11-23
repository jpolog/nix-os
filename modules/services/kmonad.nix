{ config, lib, pkgs, ... }:

with lib;

let
  cfg = config.modules.services.kmonad;

  kmonadBin = getExe config.services.kmonad.package;
  template = pkgs.writeText "kmonad-auto.kbd" cfg.autoAttach.config;
  start = pkgs.writeShellScript "kmonad-auto-start" ''
    set -eu
    dev="/dev/input/$1"
    ${pkgs.gnused}/bin/sed "s|@DEVICE@|$dev|g" ${template} > "$RUNTIME_DIRECTORY/config.kbd"
    exec ${kmonadBin} "$RUNTIME_DIRECTORY/config.kbd"
  '';
  # Never grab KMonad's own virtual output devices
  excludes = [ "*KMonad*" ] ++ cfg.autoAttach.excludeNames;
  excludeRules = concatMapStringsSep "\n"
    (n: ''ATTRS{name}=="${n}", GOTO="kmonad_auto_end"'') excludes;
in
{
  options.modules.services.kmonad = {
    enable = mkEnableOption "KMonad keyboard configuration service";

    keyboards = mkOption {
      type = types.attrsOf (types.submodule {
        options = {
          device = mkOption {
            type = types.path;
            description = "Path to the input device file.";
          };
          config = mkOption {
            type = types.lines;
            description = "KMonad configuration (.kbd) content.";
          };
        };
      });
      default = {};
      description = "Map of keyboard names to their KMonad configurations.";
    };

    autoAttach = {
      enable = mkEnableOption "attaching KMonad to every keyboard as it appears (udev-driven)";
      config = mkOption {
        type = types.lines;
        default = "";
        description = ''
          KMonad configuration used for auto-attached keyboards. The literal
          string @DEVICE@ is replaced by the event device path.
        '';
      };
      excludeNames = mkOption {
        type = types.listOf types.str;
        default = [];
        description = "Extra udev name globs (ATTRS{name}) that must not be auto-attached.";
      };
    };
  };

  config = mkIf cfg.enable (mkMerge [
    {
      # NixOS standard module for KMonad
      services.kmonad = {
        enable = true;
        keyboards = mapAttrs (name: kb: {
          inherit (kb) device config;
        }) cfg.keyboards;
      };
    }

    (mkIf cfg.autoAttach.enable {
      # One instance per keyboard event node, started on hotplug/resume and
      # bound to the device so it stops when the keyboard goes away.
      services.udev.extraRules = ''
        ACTION=="remove", GOTO="kmonad_auto_end"
        SUBSYSTEM!="input", GOTO="kmonad_auto_end"
        KERNEL!="event*", GOTO="kmonad_auto_end"
        ENV{ID_INPUT_KEYBOARD}!="1", GOTO="kmonad_auto_end"
        ENV{ID_INPUT_MOUSE}=="1", GOTO="kmonad_auto_end"
        ENV{ID_INPUT_TOUCHPAD}=="1", GOTO="kmonad_auto_end"
        ENV{ID_INPUT_POINTINGSTICK}=="1", GOTO="kmonad_auto_end"
        ${excludeRules}
        TAG+="systemd", ENV{SYSTEMD_WANTS}+="kmonad-auto@%k.service"
        LABEL="kmonad_auto_end"
      '';

      systemd.services."kmonad-auto@" = {
        description = "KMonad for /dev/input/%i";
        bindsTo = [ "dev-input-%i.device" ];
        after = [ "dev-input-%i.device" ];
        serviceConfig = {
          ExecStart = "${start} %i";
          RuntimeDirectory = "kmonad-auto-%i";
          Restart = "no";
          Nice = -20;
          DynamicUser = true;
          SupplementaryGroups = [ config.users.groups.input.name config.users.groups.uinput.name ];
          DeviceAllow = [ "/dev/uinput w" "char-input r" ];
          DevicePolicy = "closed";
          CapabilityBoundingSet = [ "" ];
          PrivateNetwork = true;
          ProtectHome = true;
          NoNewPrivileges = true;
        };
      };
    })
  ]);
}
