{
  description = "NixOS Configuration - Multi-machine development setup";

  inputs = {
    # Core
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    nixpkgs-stable.url = "github:nixos/nixpkgs/nixos-25.11";

    # Home Manager
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Hyprland ecosystem
    hyprland = {
      url = "git+https://github.com/hyprwm/Hyprland?submodules=1";
    };

    hyprland-plugins = {
      url = "github:hyprwm/hyprland-plugins";
      inputs.hyprland.follows = "hyprland";
    };

    hypridle = {
      url = "github:hyprwm/hypridle";
    };

    hyprlock = {
      url = "github:hyprwm/hyprlock";
    };

    hyprsunset = {
      url = "github:hyprwm/hyprsunset";
    };

    quickshell = {
      url = "git+https://github.com/outfoxxed/quickshell";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    noctalia = {
      url = "github:noctalia-dev/noctalia-shell";
    };

    # Nix-index for command-not-found
    nix-index-database = {
      url = "github:nix-community/nix-index-database";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Better direnv integration
    nix-direnv = {
      url = "github:nix-community/nix-direnv";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Firefox addons
    firefox-addons = {
      url = "gitlab:rycee/nur-expressions?dir=pkgs/firefox-addons";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Secrets management
    sops-nix = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Declarative disk partitioning (apollo)
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Declarative Flatpak management (used on janus for apps not in nixpkgs)
    nix-flatpak.url = "github:gmodena/nix-flatpak";

    # Spanish government digital certificate tools (AutoFirma, ConfiguradorFNMT)
    autofirma-nix.url = "github:nix-community/autofirma-nix";
  };

  outputs = { self, nixpkgs, nixpkgs-stable, home-manager, nix-index-database, firefox-addons, sops-nix, nix-flatpak, autofirma-nix, disko, ...}@inputs:
    let
      system = "x86_64-linux";
      
      # Import pkgs for dev shells and overlays
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfree = true;
      };

      # Create overlays
      overlays = [
        # Stable packages overlay
        (final: prev: {
          stable = import nixpkgs-stable {
            inherit system;
            config.allowUnfree = true;
          };
        })

        # Firefox addons
        firefox-addons.overlays.default

        # Custom packages
        (final: prev: import ./overlays { inherit prev final; })
      ];

      # Shared modules for all hosts
      sharedModules = [
        # System modules
        ./modules/system
        ./modules/desktop
        ./modules/services
        ./modules/profiles  # System-level profiles (base, desktop, development, gaming, server)
        ./modules/vms       # Virtual machine management

        # Nix-index database
        nix-index-database.nixosModules.nix-index
        { programs.nix-index-database.comma.enable = true; }

        # Secrets management
        sops-nix.nixosModules.sops

        # Apply overlays
        { nixpkgs.overlays = overlays; }
        { nixpkgs.config.allowUnfree = true; }
        
        # Home Manager NixOS module
        home-manager.nixosModules.home-manager
        {
          home-manager = {
            useGlobalPkgs = true;
            useUserPackages = true;
            extraSpecialArgs = { 
              inherit inputs; 
              flakePath = /etc/nixos;  # Pass flake path to home-manager modules
            };
            
            # Shared home-manager modules for all users
            sharedModules = [
              ./home/profiles
              ./home/programs
              ./home/services
              ./home/shell
            ];
            
            # Make home-manager activation more verbose and resilient
            verbose = true;
            backupFileExtension = "hm-backup";
          };
        }
      ];

    in
    {
      # ========================================================================
      # NixOS Configurations
      # ========================================================================
      
      nixosConfigurations = {
        # ThinkPad T14s Gen 6 AMD - Primary development machine
        ares = nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = {
            inherit inputs self;  # Pass 'self' for dev-shells reference
          };
          modules = sharedModules ++ [
            ./hosts/ares/configuration.nix
          ];
        };

        # General-use family desktop - KDE, users: jpolo, elena, fran, rosa
        janus = nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = {
            inherit inputs self;
          };
          modules = sharedModules ++ [
            nix-flatpak.nixosModules.nix-flatpak
            autofirma-nix.nixosModules.configuradorfnmt
            ./hosts/janus/configuration.nix
          ];
        };

        # Headless GPU Compute Node (Vega 56)
        vega = nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = {
            inherit inputs self;
          };
          modules = sharedModules ++ [
            ./hosts/vega/configuration.nix
          ];
        };

        # Headless Homelab Server (Intel N100, ~50 services)
        apollo = nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = {
            inherit inputs self;
          };
          modules = sharedModules ++ [
            disko.nixosModules.disko
            ./hosts/apollo/disko.nix
            ./hosts/apollo/configuration.nix
          ];
        };

        # Headless VFIO Gaming Appliance (Single-GPU passthrough to Windows VM)
        dionysus = nixpkgs.lib.nixosSystem {
          inherit system;
          specialArgs = {
            inherit inputs self;
          };
          modules = sharedModules ++ [
            ./hosts/dionysus/configuration.nix
          ];
        };
      };

      # ========================================================================
      # Development Shells
      # ========================================================================
      
      devShells.${system} = import ./dev-shells { inherit pkgs; };

      # ========================================================================
      # Formatter
      # ========================================================================
      
      formatter.${system} = pkgs.alejandra;
    };
}
