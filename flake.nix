{
  description = "oojhome container images";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      inherit (pkgs) lib;

      imageFiles = lib.filterAttrs (name: type: type == "regular" && lib.hasSuffix ".nix" name) (
        builtins.readDir ./images
      );

      images = lib.mapAttrs' (
        file: _:
        lib.nameValuePair (lib.removeSuffix ".nix" file) (pkgs.callPackage (./images + "/${file}") { })
      ) imageFiles;

      packages = images // {
        default = if images ? hello then images.hello else builtins.head (builtins.attrValues images);
      };
    in
    {
      packages.${system} = packages;

      devShells.${system}.default = pkgs.mkShell {
        packages = [
          pkgs.shellcheck
          pkgs.skopeo
        ];
      };

      formatter.${system} = pkgs.nixfmt-tree;
    };
}
