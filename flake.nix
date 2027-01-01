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
            validName = builtins.match "[a-z0-9]+(-[a-z0-9]+)*" name != null;
          in
          lib.optionals (!validName) [
            "images/${name}.nix: filename stem \"${name}\" must match [a-z0-9]+(-[a-z0-9]+)* (lowercase letters and digits separated by single hyphens; no dots)"
          ]
          ++ lib.optionals (actual != expected) [
            "images/${name}.nix: expected image name \"${expected}\", got \"${actual}\""
          ]
        ) images
      );

      checkImageNames =
        if imageNameErrors == [ ] then
          pkgs.writeText "check-image-names" "ok\n"
        else
          throw (lib.concatStringsSep "\n" imageNameErrors);

      scriptFiles = lib.mapAttrsToList (name: _: ./scripts + "/${name}") (
        lib.filterAttrs (name: type: type == "regular" && lib.hasSuffix ".sh" name) (
          builtins.readDir ./scripts
        )
      );

      pushImage = pkgs.writeShellApplication {
        name = "push-image";
        runtimeInputs = [
          pkgs.skopeo
          pkgs.coreutils
          pkgs.gnutar
          pkgs.jq
        ];
        text = builtins.readFile ./scripts/push-image.sh;
      };

      validate = pkgs.writeShellApplication {
        name = "validate";
        text = builtins.readFile ./scripts/validate.sh;
      };

      tests = pkgs.writeShellApplication {
        name = "test";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.gnutar
          pkgs.jq
        ];
        text = builtins.readFile ./scripts/test.sh;
      };

      checkShellcheck = pkgs.runCommand "check-shellcheck" { } ''
        ${pkgs.shellcheck}/bin/shellcheck ${lib.escapeShellArgs scriptFiles} > $out
      '';

      checkImages = pkgs.linkFarm "images" (
        lib.mapAttrsToList (name: image: {
          inherit name;
          path = image;
        }) images
      );
    in
    {
      packages.${system} = images;

      checks.${system} = {
        image-names = checkImageNames;
        images = checkImages;
        shellcheck = checkShellcheck;
      };

      apps.${system} = {
        push-image = {
          type = "app";
          program = "${pushImage}/bin/push-image";
          meta.description = "Push an image tarball to GHCR";
        };
        validate = {
          type = "app";
          program = "${validate}/bin/validate";
          meta.description = "Run flake checks in a containers checkout";
        };
        test = {
          type = "app";
          program = "${tests}/bin/test";
          meta.description = "Run validation and push-image guard tests";
        };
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
