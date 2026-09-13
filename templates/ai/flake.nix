{
  description = "AI / ML development environment";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
  };

  outputs =
    { self, nixpkgs }:
    let
      systems = [
        "x86_64-linux"
        "aarch64-linux"
        "aarch64-darwin"
      ];

      forAllSystems =
        f:
        nixpkgs.lib.genAttrs systems (
          system:
          f (import nixpkgs {
            inherit system;
            config.allowUnfree = true;
          })
        );

      # ── mkflake:packages ────────────────────────────────────────────────
      # `mkflake` rewrites everything between these two markers. Edit by hand
      # freely -- just keep the markers so the tool can find the list again.
      # This single list feeds both the devShell and the container image, so
      # the two can never drift apart.
      projectPackages =
        pkgs: with pkgs; [
          python312
          python312Packages.pip
          uv

          # Core numerical stack
          python312Packages.numpy
          python312Packages.pandas
          python312Packages.matplotlib
          python312Packages.scikit-learn

          # Notebooks
          python312Packages.jupyterlab
          python312Packages.ipykernel

          # Linting, formatting, types
          ruff
          pyright
        ];
      # ── mkflake:end ─────────────────────────────────────────────────────
    in
    {
      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShell {
          name = "ai-dev";
          packages = projectPackages pkgs;

          shellHook = ''
            echo "AI/ML shell -- Python $(python3 --version | cut -d' ' -f2)"
            export UV_PYTHON_DOWNLOADS=never
            # Torch/CUDA wheels are huge and move fast; install them into a
            # venv unless you specifically need a reproducible build of them.
            [ -d .venv ] && source .venv/bin/activate
          '';
        };
      });

      # Reproducible OCI image carrying exactly this shell's toolchain.
      #   nix build .#docker && docker load < result
      # Or, without materialising a multi-GB tarball in /nix/store:
      #   nix run .#docker-stream | docker load
      packages = forAllSystems (
        pkgs:
        let
          imageArgs = {
            name = "ai";
            tag = "latest";
            contents = [
              pkgs.dockerTools.caCertificates # real TLS trust store
              pkgs.dockerTools.fakeNss # /etc/passwd for the non-root user
              pkgs.dockerTools.binSh
              pkgs.dockerTools.usrBinEnv
              pkgs.bashInteractive
              pkgs.coreutils
            ]
            ++ projectPackages pkgs;

            maxLayers = 100;
            # Epoch timestamp: keeps the image digest reproducible. Switch to
            # "now" only if you actually need the build time recorded.
            created = "1970-01-01T00:00:01Z";

            enableFakechroot = true;
            fakeRootCommands = ''
              mkdir -p ./workspace ./tmp && chmod 1777 ./tmp
            '';

            config = {
              WorkingDir = "/workspace";
              User = "65534:65534"; # nobody:nobody, from fakeNss
              Env = [
                "PATH=/bin:/usr/bin"
                "SSL_CERT_FILE=/etc/ssl/certs/ca-bundle.crt"
                "LANG=C.UTF-8"
              ];
              Cmd = [ "/bin/bash" ];
            };
          };
        in
        {
          docker = pkgs.dockerTools.buildLayeredImage imageArgs;
          docker-stream = pkgs.dockerTools.streamLayeredImage imageArgs;
        }
      );

      formatter = forAllSystems (pkgs: pkgs.nixfmt-tree);
    };
}
