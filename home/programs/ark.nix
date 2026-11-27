{ config, pkgs, lib, ... }:

{
  home.packages = with pkgs; lib.optionals stdenv.hostPlatform.isLinux [
    kdePackages.ark
  ];
}