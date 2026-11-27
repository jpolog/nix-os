{
  config,
  lib,
  ...
}:
# Prompt: Pure-style two-line layout, minimal by default, loud only when
# something needs attention.
#
#   jpolo@apollo ~/nixos/home  main* ⇡1  󱄅                 3s ✦1 ✘127
#   ❯
#
# Line 1, left:  user@host (SSH or root only), path, branch, git state,
#                nix shell / venv indicators.
# Line 1, right: duration (>2 s), background jobs, exit code on failure.
# Line 2:        ❯ (red after a failure, ❮ in vi normal mode).
#
# Colours are the terminal's ANSI palette, not hex: the prompt follows the
# terminal theme (Catppuccin in Ghostty, Noctalia's palette on ares).
# Toolchain versions are left out on purpose; direnv dev-shells set them.
let
  inherit (lib) concatStrings mkIf;
in {
  config = mkIf config.home.profiles.cli.enable {
    programs.starship = {
      enable = true;
      enableZshIntegration = true;

      settings = {
        add_newline = true;
        command_timeout = 500; # never let a slow git repo stall the prompt

        format = concatStrings [
          "$username"
          "$hostname"
          "$directory"
          "$git_branch"
          "$git_state"
          "$git_status"
          "$nix_shell"
          "$python"
          "$sudo"
          "$fill"
          "$cmd_duration"
          "$jobs"
          "$status"
          "$line_break"
          "$character"
        ];

        fill.symbol = " ";

        # --- Who / where ----------------------------------------------------
        username = {
          show_always = false; # only over SSH or as root
          style_user = "yellow";
          style_root = "bold red";
          format = "[$user]($style)";
        };

        hostname = {
          ssh_only = true;
          style = "yellow";
          format = "[@$hostname]($style) ";
        };

        directory = {
          style = "blue";
          repo_root_style = "bold blue"; # the repo name stands out
          truncation_length = 4;
          truncate_to_repo = true;
          truncation_symbol = "";
          read_only = " 󰌾";
          read_only_style = "red";
          format = "[$path]($style)[$read_only]($read_only_style) ";
          repo_root_format = "[$before_root_path]($style)[$repo_root]($repo_root_style)[$path]($style)[$read_only]($read_only_style) ";
        };

        # --- Git ------------------------------------------------------------
        git_branch = {
          symbol = "";
          style = "bright-black";
          format = "[$symbol$branch(:$remote_branch)]($style)";
          only_attached = false;
        };

        # rebase / merge / bisect in progress, with step count
        git_state = {
          style = "bright-black";
          format = " [$state( $progress_current/$progress_total)]($style)";
        };

        git_status = {
          style = "cyan";
          format = "([$conflicted$stashed$deleted$renamed$modified$typechanged$staged$untracked]($style))( [$ahead_behind](cyan)) ";
          conflicted = "=";
          stashed = "≡";
          deleted = "✘";
          renamed = "»";
          modified = "*";
          typechanged = "";
          staged = "+";
          untracked = "?";
          ahead = "⇡$count";
          behind = "⇣$count";
          diverged = "⇡$ahead_count⇣$behind_count";
          up_to_date = "";
        };

        # --- Environment ----------------------------------------------------
        nix_shell = {
          symbol = "󱄅";
          style = "blue";
          impure_msg = "";
          pure_msg = "";
          format = "[$symbol]($style) ";
        };

        # Only the virtualenv name, and only when one is active
        python = {
          style = "yellow";
          format = "[(\\($virtualenv\\) )]($style)";
          detect_extensions = [];
          detect_files = [];
        };

        # Cached sudo credentials: the next sudo won't ask
        sudo = {
          disabled = false;
          symbol = "";
          style = "red";
          format = "[$symbol]($style) ";
        };

        # --- Last command ---------------------------------------------------
        cmd_duration = {
          min_time = 2000;
          style = "yellow";
          format = "[$duration]($style) ";
        };

        jobs = {
          symbol = "✦";
          style = "purple";
          number_threshold = 1;
          format = "[$symbol$number]($style) ";
        };

        status = {
          disabled = false;
          symbol = "✘";
          style = "red";
          map_symbol = false;
          format = "[$symbol$status]($style) ";
          recognize_signal_code = true;
        };

        character = {
          success_symbol = "[❯](purple)";
          error_symbol = "[❯](red)";
          vimcmd_symbol = "[❮](green)";
          vimcmd_replace_one_symbol = "[❮](purple)";
          vimcmd_replace_symbol = "[❮](purple)";
          vimcmd_visual_symbol = "[❮](yellow)";
        };
      };
    };
  };
}
