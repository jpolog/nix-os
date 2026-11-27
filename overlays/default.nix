{
  prev,
  final,
}: {
  # Upgrade Bun to 1.4.4 to satisfy oh-my-pi requirements (omp >= 18.13.3 needs bun >= 1.4.4;
  # the locked nixpkgs ships 1.3.13 as of 02-11-2026)
  bun = if !prev.stdenv.hostPlatform.isLinux then prev.bun else prev.bun.overrideAttrs (oldAttrs: rec {
    version = "1.4.4";
    src = final.fetchurl {
      url = "https://github.com/oven-sh/bun/releases/download/bun-v${version}/bun-linux-x64.zip";
      sha256 = "0p1rrgy55nry189wdnrlfl3xib8pag2iavcs1yg1b00b5gxwp35z";
    };
  });

  # Custom scripts and utilities
  # Add your own packages here

  # Example: Custom script
  my-custom-tool = prev.writeShellScriptBin "my-tool" ''
    echo "Custom tool"
  '';

  # Fix NixOS/nixpkgs #561292: Zotero crashes on startup during fulltext indexing of HTML
  # attachments due to an IPDL protocol error when loading blob: URLs under Firefox ESR 140.15.
  zotero =
    prev.runCommand "zotero-${prev.zotero.version}" {
      pname = prev.zotero.pname;
      version = prev.zotero.version;
      meta = prev.zotero.meta;
      passthru =
        (prev.zotero.passthru or {})
        // {
          unpatched = prev.zotero;
        };
      nativeBuildInputs = [final.zip final.unzip];
    } ''
      mkdir -p $out
      cp -r ${prev.zotero}/* $out/
      chmod -R u+w $out

      substituteInPlace $out/bin/zotero \
        --replace-fail "${prev.zotero}" "$out"

      workdir=$(mktemp -d)
      unzip -q $out/lib/app/omni.ja chrome/content/zotero/xpcom/fulltext.js -d "$workdir"
      substituteInPlace "$workdir/chrome/content/zotero/xpcom/fulltext.js" \
        --replace-fail 'await browser.load(blobURL);' 'await browser.load(Zotero.File.pathToFileURI(path));'
      (cd "$workdir" && zip -q9 $out/lib/app/omni.ja chrome/content/zotero/xpcom/fulltext.js)
      rm -rf "$workdir"
    '';

}
