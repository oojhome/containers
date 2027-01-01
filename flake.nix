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

      imageNames = map (lib.removeSuffix ".nix") (builtins.attrNames imageFiles);

      imageRepositories = lib.genAttrs imageNames (name: "ghcr.io/oojhome/${name}-public");

      images = lib.mapAttrs' (
        name: repository:
        lib.nameValuePair name (
          pkgs.callPackage (./images + "/${name}.nix") {
            imageName = name;
            imageRepository = repository;
          }
        )
      ) imageRepositories;

      imageNameErrors = lib.concatLists (
        lib.mapAttrsToList (
          name: image:
          let
            expected = imageRepositories.${name};
            actual = image.imageName or "<missing>";
          in
          lib.optionals (actual != expected) [
            "images/${name}.nix: expected image name \"${expected}\", got \"${actual}\""
          ]
        ) images
      );

      checkImageNames =
        if imageNameErrors == [ ] then
          pkgs.writeText "check-image-names" "ok\n"
        else
          throw (lib.concatStringsSep "\n" imageNameErrors);

      pushImage = pkgs.writeShellApplication {
        name = "push-image";
        runtimeInputs = [
          pkgs.skopeo
          pkgs.coreutils
        ];
        text = builtins.readFile ./scripts/push-image.sh;
      };

      packages = images // {
        default = if images ? hello then images.hello else builtins.head (builtins.attrValues images);
      };
    in
    {
      packages.${system} = packages;

      imageRepositories.${system} = imageRepositories;

      checks.${system}.image-names = checkImageNames;

      apps.${system}.push-image = {
        type = "app";
        program = "${pushImage}/bin/push-image";
      };

      devShells.${system}.default = pkgs.mkShell {
        packages = [
          pkgs.shellcheck
          pkgs.skopeo
        ];
      };

      formatter.${system} = pkgs.nixfmt-tree;
    };
}
