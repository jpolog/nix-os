{ config, pkgs, ... }:

{
  imports = [
    ./bluetooth-audio.nix
    ./hdmi-audio.nix
    ./hyprsunset.nix
    ./mako.nix
    ./media-automations.nix
    ./ollama.nix
  ];
}
