{ config, pkgs, ... }:

{
  imports = [
    ./hdmi-audio.nix
    ./hyprsunset.nix
    ./mako.nix
    ./media-automations.nix
    ./ollama.nix
  ];
}
