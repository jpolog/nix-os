{ config, pkgs, lib, ... }:

with lib;

{
  config = mkIf config.home.profiles.cli.enable {
    # Syntax-highlighted, word-level diffs. `programs.git.delta` is deprecated in
    # favour of this, and enableGitIntegration must now be explicit. It wires up
    # pager.diff/log/show/blame and interactive.diffFilter, so git and lazygit
    # both pick it up.
    programs.delta = {
      enable = true;
      enableGitIntegration = true;
      options = {
        navigate = true;      # n / N jump between files in the pager
        line-numbers = true;
        side-by-side = false; # `delta -s` on demand when a diff warrants it
        hyperlinks = true;
      };
    };

    programs.git = {
      enable = true;
      lfs.enable = true;


      settings = {
        user = {
          name = lib.mkDefault "Your Name";
          email = lib.mkDefault "your.email@example.com";
        };
        
        alias = {
          st = "status";
          co = "checkout";
          br = "branch";
          ci = "commit";
          unstage = "reset HEAD --";
          last = "log -1 HEAD";
          lg = "log --graph --oneline --decorate --all";
        };
        
        init.defaultBranch = "main";
        pull.rebase = true;
        push.autoSetupRemote = true;
        core.editor = "nvim";
        safe.directory = "/etc/nixos";
      };
    };
    
    programs.gh = {
      enable = true;
      settings = {
        git_protocol = "ssh";
        editor = "nvim";
      };
    };
  };
}
