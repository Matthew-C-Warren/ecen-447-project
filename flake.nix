{
  description = "ECEN 447 project dev shell (LaTeX report toolchain)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = import nixpkgs { inherit system; };

        texlive = pkgs.texliveSmall.withPackages (ps: with ps; [
          times
          psnfss # provides mathptmx.sty
          helvetic # phv metric/virtual fonts pulled in by times.sty's sans-serif default
          courier # pcr metric/virtual fonts pulled in by times.sty's typewriter default
          caption
          titlesec
          cite
          xurl
          tipa
          setspace
          geometry
          hyperref
          float
          amsmath
          amsfonts
          rsfs # Ralph Smith's Formal Script font, used by amsmath/amssymb math alphabets
          latexmk
        ]);
      in
      {
        devShells.default = pkgs.mkShell {
          packages = [ texlive pkgs.just ];
        };
      });
}
