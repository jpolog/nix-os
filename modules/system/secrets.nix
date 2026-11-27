{ config, pkgs, ... }:

{
  # SOPS (Secrets OPerationS) for managing encrypted secrets in git
  # 
  # Setup instructions:
  # 1. Generate an age key:
  #    $ mkdir -p ~/.config/sops/age
  #    $ age-keygen -o ~/.config/sops/age/keys.txt
  #
  # 2. Create .sops.yaml in repository root:
  #    keys:
  #      - &admin_jpolo YOUR_PUBLIC_AGE_KEY_HERE
  #    creation_rules:
  #      - path_regex: secrets/.*\.yaml$
  #        key_groups:
  #          - age:
  #            - *admin_jpolo
  #
  # 3. Create a secret file:
  #    $ sops secrets/example.yaml
  #
  # 4. Reference secrets in NixOS config:
  #    sops.secrets."example/password" = {
  #      sopsFile = ./secrets/example.yaml;
  #    };
  
  # SOPS configuration
  sops = {
    # Default sops file location
    defaultSopsFile = ../../secrets/secrets.yaml;
    
    # Validate sops files on build
    validateSopsFiles = true; 
    
    # Age key file location
    age = {
      # Key file for decryption
      keyFile = "/home/jpolo/.config/sops/age/keys.txt";
      
      # Generate key file if it doesn't exist
      generateKey = true; # You generated it manually
      
      # SSH host key can be used instead
      # sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
    };
    
    # Secrets configuration
    secrets = {
      ssh_key = {
        owner = "jpolo";
        path = "/home/jpolo/.ssh/id_ed25519"; 
        mode = "0600";
      };

      id_um = {
        owner = "jpolo";
        path = "/home/jpolo/.ssh/id_um";
        mode = "0600";
      };
      
      # Tailscale Auth Key
      tailscale_key = {
        # Only root needs to read this for the tailscale daemon
        owner = "root";
        mode = "0400";
      };

      gemini_api_key = {
        owner = "jpolo";
        mode = "0400";
      };

      # Ollama Cloud (ollama.com). Feeds both omp providers: the local-daemon
      # "ollama" provider (OLLAMA_API_KEY) and the direct "ollama-cloud"
      # provider (OLLAMA_CLOUD_API_KEY).
      ollama_api_key = {
        owner = "jpolo";
        mode = "0400";
      };

      # More Ollama Cloud accounts. The omp wrapper picks account 1, 2 or 3 from
      # ~/.local/state/omp/ollama-account (`just omp-account N`), no rebuild needed.
      ollama_api_key_2 = {
        owner = "jpolo";
        mode = "0400";
      };
      ollama_api_key_3 = {
        owner = "jpolo";
        mode = "0400";
      };

      openrouter_api_key = {
        owner = "jpolo";
        mode = "0400";
      };
    };

    # Provider credentials for omp (Oh My Pi), rendered to a tmpfs-backed file
    # outside /nix/store. Sourced by the omp wrapper, never by the login shell.
    templates."omp-env" = {
      path = "/home/jpolo/.config/omp/env";
      owner = "jpolo";
      mode = "0600";
      content = ''
        export OLLAMA_KEY_1=${config.sops.placeholder.ollama_api_key}
        export OLLAMA_KEY_2=${config.sops.placeholder.ollama_api_key_2}
        export OLLAMA_KEY_3=${config.sops.placeholder.ollama_api_key_3}
        export OLLAMA_API_KEY=${config.sops.placeholder.ollama_api_key}
        export OLLAMA_CLOUD_API_KEY=${config.sops.placeholder.ollama_api_key}
        export OPENROUTER_API_KEY=${config.sops.placeholder.openrouter_api_key}
      '';
    };
  };
  
  # Install sops for manual secret management
  environment.systemPackages = with pkgs; [
    sops
    age
    ssh-to-age  # Convert SSH keys to age keys
  ];
  
  # Example home-manager secrets integration
  # home-manager.users.jpolo = {
  #   home.file.".ssh/id_ed25519" = {
  #     source = config.sops.secrets."ssh/private-key".path;
  #   };
  # };
}
