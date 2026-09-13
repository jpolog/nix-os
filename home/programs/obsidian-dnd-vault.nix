{ pkgs, ... }:
{
  home.file."Vault/dnd/.obsidian/plugins/fantasy-statblocks".source = pkgs.stdenv.mkDerivation {
    name = "fantasy-statblocks";
    srcs = [
      (pkgs.fetchurl { url = "https://github.com/Obsidian-TTRPG-Community/fantasy-statblocks/releases/download/4.10.3/main.js"; sha256 = "1il36ff9alynqj0hvwqglqsgqiya5n110a0wixv6azdwndhny4zv"; name = "main.js"; })
      (pkgs.fetchurl { url = "https://github.com/Obsidian-TTRPG-Community/fantasy-statblocks/releases/download/4.10.3/manifest.json"; sha256 = "0s093xigds0dw9cvwq3kd67ybf3q6a0yg0j189aicbw4k8wn8n8b"; name = "manifest.json"; })
      (pkgs.fetchurl { url = "https://github.com/Obsidian-TTRPG-Community/fantasy-statblocks/releases/download/4.10.3/styles.css"; sha256 = "0fzi6fbmbpvvdjv3dygcddl57m53gp5xdihzzciihk6218sm2gli"; name = "styles.css"; })
    ];
    sourceRoot = ".";
    unpackPhase = "";
    installPhase = ''
      mkdir -p $out
      for src in $srcs; do
        # Extract the name from the store path
        filename=$(stripHash $src)
        cp $src $out/$filename
      done
    '';
  };
  home.file."Vault/dnd/.obsidian/plugins/initiative-tracker".source = pkgs.stdenv.mkDerivation {
    name = "initiative-tracker";
    srcs = [
      (pkgs.fetchurl { url = "https://github.com/Obsidian-TTRPG-Community/initiative-tracker/releases/download/13.0.21/main.js"; sha256 = "197l5xl2pwqj11ffhhlbd2x74cvaxklaqq1n732h09prmfra0ba7"; name = "main.js"; })
      (pkgs.fetchurl { url = "https://github.com/Obsidian-TTRPG-Community/initiative-tracker/releases/download/13.0.21/manifest.json"; sha256 = "1x2wqm94c2b096cl23x8gmqvkigbxhlb55p6mkrig0hhlfw7cckm"; name = "manifest.json"; })
      (pkgs.fetchurl { url = "https://github.com/Obsidian-TTRPG-Community/initiative-tracker/releases/download/13.0.21/styles.css"; sha256 = "0jf0gaiy89wcy2613yz798xn91blswwsrlw67w0zmljnh6vh12c2"; name = "styles.css"; })
    ];
    sourceRoot = ".";
    unpackPhase = "";
    installPhase = ''
      mkdir -p $out
      for src in $srcs; do
        # Extract the name from the store path
        filename=$(stripHash $src)
        cp $src $out/$filename
      done
    '';
  };
  home.file."Vault/dnd/.obsidian/plugins/obsidian-leaflet".source = pkgs.stdenv.mkDerivation {
    name = "obsidian-leaflet";
    srcs = [
      (pkgs.fetchurl { url = "https://github.com/javalent/obsidian-leaflet/releases/download/6.0.5/main.js"; sha256 = "12fa6idfhmibp9cnhjwrwp17ppfy52940mg5q0z4bavz1bamr1wn"; name = "main.js"; })
      (pkgs.fetchurl { url = "https://github.com/javalent/obsidian-leaflet/releases/download/6.0.5/manifest.json"; sha256 = "02nrl6g4vjjxhwix6i9j4fggvj2j8ihfa7gr53qlymm63svjjmsy"; name = "manifest.json"; })
      (pkgs.fetchurl { url = "https://github.com/javalent/obsidian-leaflet/releases/download/6.0.5/styles.css"; sha256 = "0rrwm7gqlg7156y9ihh0y1dh91dmkb9pzv4bdpz4c37zpsqxjifr"; name = "styles.css"; })
    ];
    sourceRoot = ".";
    unpackPhase = "";
    installPhase = ''
      mkdir -p $out
      for src in $srcs; do
        # Extract the name from the store path
        filename=$(stripHash $src)
        cp $src $out/$filename
      done
    '';
  };
  home.file."Vault/dnd/.obsidian/plugins/dice-roller".source = pkgs.stdenv.mkDerivation {
    name = "dice-roller";
    srcs = [
      (pkgs.fetchurl { url = "https://github.com/Obsidian-TTRPG-Community/dice-roller/releases/download/11.4.2/main.js"; sha256 = "0h9y1ff2sc54iwd44phszjwrqw8s7hg33kz9fqvyplyrrakrwl80"; name = "main.js"; })
      (pkgs.fetchurl { url = "https://github.com/Obsidian-TTRPG-Community/dice-roller/releases/download/11.4.2/manifest.json"; sha256 = "1vf350kp4m91krcvdlscvwcq3kbi4063vsl9mnhczwk3w9j4xrqn"; name = "manifest.json"; })
      (pkgs.fetchurl { url = "https://github.com/Obsidian-TTRPG-Community/dice-roller/releases/download/11.4.2/styles.css"; sha256 = "15gr3d4q6g7k76aj1hrvhpn17l1fzmh3l2xn5ax8lrxl854c5f69"; name = "styles.css"; })
    ];
    sourceRoot = ".";
    unpackPhase = "";
    installPhase = ''
      mkdir -p $out
      for src in $srcs; do
        # Extract the name from the store path
        filename=$(stripHash $src)
        cp $src $out/$filename
      done
    '';
  };
  home.file."Vault/dnd/.obsidian/plugins/dataview".source = pkgs.stdenv.mkDerivation {
    name = "dataview";
    srcs = [
      (pkgs.fetchurl { url = "https://github.com/blacksmithgu/obsidian-dataview/releases/download/0.5.70/main.js"; sha256 = "003xxdhm3x6jy8j9sg9fasf2glzv5c7clpspfc787bdg21qczcbb"; name = "main.js"; })
      (pkgs.fetchurl { url = "https://github.com/blacksmithgu/obsidian-dataview/releases/download/0.5.70/manifest.json"; sha256 = "11b150b0dybjcjbnw1874bkyax15mswyqy8wb62ipa1d253xndcj"; name = "manifest.json"; })
      (pkgs.fetchurl { url = "https://github.com/blacksmithgu/obsidian-dataview/releases/download/0.5.70/styles.css"; sha256 = "1s8xmbvg6lp9c8bndvhc6ksd7i2v4pykffi3lydrh3z06a8ds1ik"; name = "styles.css"; })
    ];
    sourceRoot = ".";
    unpackPhase = "";
    installPhase = ''
      mkdir -p $out
      for src in $srcs; do
        # Extract the name from the store path
        filename=$(stripHash $src)
        cp $src $out/$filename
      done
    '';
  };
  home.file."Vault/dnd/.obsidian/plugins/templater".source = pkgs.stdenv.mkDerivation {
    name = "templater";
    srcs = [
      (pkgs.fetchurl { url = "https://github.com/SilentVoid13/Templater/releases/download/2.25.0/main.js"; sha256 = "0knzpg73zvfplpc2gzy1xkdv54q0ya41af67pkjkvfyki877jaba"; name = "main.js"; })
      (pkgs.fetchurl { url = "https://github.com/SilentVoid13/Templater/releases/download/2.25.0/manifest.json"; sha256 = "1r3i07gdny4pf3j2v4g3riv286mf9ni704vrpgp1idf8za45363m"; name = "manifest.json"; })
      (pkgs.fetchurl { url = "https://github.com/SilentVoid13/Templater/releases/download/2.25.0/styles.css"; sha256 = "1pnq8mmpq9janhxj2z71hbd2gc54ysvzqd9ygqwryrq2wqxhd57b"; name = "styles.css"; })
    ];
    sourceRoot = ".";
    unpackPhase = "";
    installPhase = ''
      mkdir -p $out
      for src in $srcs; do
        # Extract the name from the store path
        filename=$(stripHash $src)
        cp $src $out/$filename
      done
    '';
  };
  home.file."Vault/dnd/.obsidian/plugins/admonitions".source = pkgs.stdenv.mkDerivation {
    name = "admonitions";
    srcs = [
      (pkgs.fetchurl { url = "https://github.com/ebullient/obsidian-admonition/releases/download/12.0.5/main.js"; sha256 = "1q928zi48ydq6ph7bb2ks3mka28nqii2kmd5w31j8w4z2zxmb919"; name = "main.js"; })
      (pkgs.fetchurl { url = "https://github.com/ebullient/obsidian-admonition/releases/download/12.0.5/manifest.json"; sha256 = "0g74r294g696db1j6hl26qs3gqr3ri0hn4l60gsjzz8b63ilas7m"; name = "manifest.json"; })
      (pkgs.fetchurl { url = "https://github.com/ebullient/obsidian-admonition/releases/download/12.0.5/styles.css"; sha256 = "1315m2fiqzvc1pdk2i3zhrvyfb09pd3rfhdc23y6b8dbk60k5lq9"; name = "styles.css"; })
    ];
    sourceRoot = ".";
    unpackPhase = "";
    installPhase = ''
      mkdir -p $out
      for src in $srcs; do
        # Extract the name from the store path
        filename=$(stripHash $src)
        cp $src $out/$filename
      done
    '';
  };
}
