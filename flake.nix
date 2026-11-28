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

    # ------------------------------------------------------------------
    # macOS (athena)
    # ------------------------------------------------------------------
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Homebrew itself, installed and pinned by Nix. The taps are flake
    # inputs too, so cask versions are locked in flake.lock like everything
    # else and only move on `nix flake update`.
    nix-homebrew.url = "github:zhaofengli/nix-homebrew";
    homebrew-core = {
      url = "github:homebrew/homebrew-core";
      flake = false;
    };
    homebrew-cask = {
      url = "github:homebrew/homebrew-cask";
      flake = false;
    };


    # Board support; hermes takes the Raspberry Pi kernel from here
    nixos-hardware.url = "github:NixOS/nixos-hardware";

    # Scrolling (niri-style) tiling window manager for macOS
    paneru.url = "github:karinushka/paneru";
  };

  outputs = { self, nixpkgs, nixpkgs-stable, home-manager, nix-index-database, firefox-addons, sops-nix, nix-flatpak, autofirma-nix, disko, nix-darwin, nix-homebrew, paneru, ...}@inputs:
    let
      system = "x86_64-linux";
      supportedSystems = [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ];
      forAllSystems = nixpkgs.lib.genAttrs supportedSystems;
      pkgsFor = forAllSystems (sys: import nixpkgs {
        system = sys;
        config.allowUnfree = true;
      });
      
      # Import pkgs for dev shells and overlays
      pkgs = pkgsFor.${system};

      # Spanish gov certificate tools (AutoFirma is a Home Manager module, see
      # home/programs/firefox.nix). DNIeRemote is intentionally not imported:
      # it is a vendor binary that needs the EOL openssl_1_1.
      autofirmaModules = [
        autofirma-nix.nixosModules.configuradorfnmt
      ];

      # Create overlays
      overlays = [
        # Stable packages overlay
        (final: prev: {
          stable = import nixpkgs-stable {
            inherit (prev.stdenv.hostPlatform) system;
            config.allowUnfree = true;
          };
        })

        # Firefox addons
        firefox-addons.overlays.default

        # Custom packages
        (final: prev: import ./overlays { inherit prev final; })
      ];

      # Home Manager settings shared by NixOS and nix-darwin hosts
      mkHomeManager = { flakePath, extraSharedModules ? [ ] }: {
        home-manager = {
          useGlobalPkgs = true;
          useUserPackages = true;
          extraSpecialArgs = {
            inherit inputs flakePath;  # flakePath: where this repo lives on the host
          };

          # Shared home-manager modules for all users
          sharedModules = [
            ./home/profiles
            ./home/programs
            ./home/services
            ./home/shell
          ] ++ extraSharedModules;

          # Make home-manager activation more verbose and resilient
          verbose = true;
          backupFileExtension = "hm-backup";
        };
      };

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
        (mkHomeManager {
          flakePath = /etc/nixos;
          # Declares programs.autofirma (enabled in home/programs/firefox.nix)
          extraSharedModules = [ autofirma-nix.homeManagerModules.autofirma ];
        })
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
            nix-flatpak.nixosModules.nix-flatpak
          ] ++ autofirmaModules ++ [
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
          ] ++ autofirmaModules ++ [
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

        # Raspberry Pi 3 B+: LAN DNS (AdGuard Home) + mains canary for apollo.
        # Lean on purpose: no sharedModules (1 GB RAM, built on ares).
        hermes = nixpkgs.lib.nixosSystem {
          specialArgs = {
            inherit inputs self;
          };
          modules = [
            ./hosts/hermes/configuration.nix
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
      # nix-darwin Configurations
      # ========================================================================

      darwinConfigurations = {
        # MacBook Pro (Apple Silicon) - work + PhD. Repo cloned at ~/nixos.
        athena = nix-darwin.lib.darwinSystem {
          specialArgs = {
            inherit inputs self;
          };
          modules = [
            ./modules/darwin
            nix-homebrew.darwinModules.nix-homebrew
            paneru.darwinModules.paneru
            nix-index-database.darwinModules.nix-index
            { programs.nix-index-database.comma.enable = true; }
            { nixpkgs.overlays = overlays; }

            home-manager.darwinModules.home-manager
            (mkHomeManager {
              flakePath = "/Users/jpolo/nixos";
              extraSharedModules = [
                # Only declares programs.autofirma (firefox.nix sets it under a
                # mkIf that is off here); nothing gets installed.
                autofirma-nix.homeManagerModules.autofirma
                # SSH keys from secrets/athena.yaml (hosts/athena/home.nix)
                sops-nix.homeManagerModules.sops
              ];
            })

            ./hosts/athena/configuration.nix
          ];
        };
      };

      # ========================================================================
      # Development Shells
      # ========================================================================
      
      devShells = forAllSystems (sys: import ./dev-shells { pkgs = pkgsFor.${sys}; });

      # ========================================================================
      # Container images
      # ========================================================================
      #
      # Each dev shell also ships as a reproducible OCI image built from its own
      # closure -- no base image, no Dockerfile, and the shell and the container
      # can never drift apart because both read the same package list.
      #
      #   nix build .#docker-python && docker load < result
      #   nix run   .#docker-python-stream | docker load   # no tarball in the store
      #
      # See ./lib/docker.nix for the builder and the reasoning behind the
      # buildLayeredImage / epoch-timestamp choices.
      packages.${system} =
        let
          dockerLib = import ./lib/docker.nix { inherit pkgs; };
          shells = import ./dev-shells { inherit pkgs; };

          images = nixpkgs.lib.mapAttrs' (
            shellName: devShell:
            nixpkgs.lib.nameValuePair "docker-${shellName}" (dockerLib.mkDevImage {
              inherit devShell;
              name = "${shellName}-dev";
              labels."org.opencontainers.image.source" = "https://github.com/jpolo/nixos-config";
            })
          ) shells;

          streamed = nixpkgs.lib.mapAttrs' (
            shellName: devShell:
            nixpkgs.lib.nameValuePair "docker-${shellName}-stream" (dockerLib.mkDevStreamedImage {
              inherit devShell;
              name = "${shellName}-dev";
            })
          ) shells;
        in
        images // streamed;

      # ========================================================================
      # Project templates
      # ========================================================================
      #
      #   nix flake init -t /etc/nixos#python
      #
      # or `mkflake` for the interactive picker (scripts/dev/mkflake), which
      # starts from these same templates and lets you toggle package groups.
      templates = {
        default = self.templates.generic;

        generic = {
          path = ./templates/generic;
          description = "Minimal flake devShell + reproducible container image";
        };
        python = {
          path = ./templates/python;
          description = "Python 3.12 devShell (uv, ruff, pyright) + container image";
        };
        ai = {
          path = ./templates/ai;
          description = "AI/ML devShell (numpy, pandas, sklearn, jupyter) + container image";
        };
        rust = {
          path = ./templates/rust;
          description = "Rust devShell (cargo, clippy, rust-analyzer) + container image";
        };
        node = {
          path = ./templates/node;
          description = "Node.js 22 / TypeScript devShell + container image";
        };
        go = {
          path = ./templates/go;
          description = "Go devShell (gopls, delve) + container image";
        };
      };

      # ========================================================================
      # Checks - `nix flake check`, and what CI runs
      # ========================================================================
      #
      # The important one is `hosts`: it forces evaluation of every entry in
      # nixosConfigurations. Evaluation is what breaks on a nixpkgs bump when an
      # option is renamed or removed, and it breaks silently - a host nobody has
      # rebuilt lately can be broken for months. Forcing the drvPath is cheap
      # (no building) and catches exactly that class of failure.
      checks.${system} = {
        hosts = pkgs.runCommand "check-hosts-evaluate" { } ''
          ${builtins.concatStringsSep "\n" (
            nixpkgs.lib.mapAttrsToList
              (name: cfg: "echo '${name}: ${cfg.config.system.build.toplevel.drvPath}'")
              self.nixosConfigurations
          )}
          ${builtins.concatStringsSep "\n" (
            nixpkgs.lib.mapAttrsToList
              (name: cfg: "echo '${name}: ${cfg.config.system.build.toplevel.drvPath}'")
              self.darwinConfigurations
          )}
          touch $out
        '';

        lint = pkgs.runCommand "check-nix-lint" {
          nativeBuildInputs = [ pkgs.statix pkgs.deadnix ];
        } ''
          cd ${self}
          statix check .
          deadnix --fail .
          touch $out
        '';

        format = pkgs.runCommand "check-nix-format" {
          nativeBuildInputs = [ pkgs.alejandra ];
        } ''
          alejandra --check ${self}
          touch $out
        '';
      };

      # ========================================================================
      # Formatter
      # ========================================================================
      
      formatter.${system} = pkgs.alejandra;
    };
}
