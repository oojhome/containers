{
  description = "oojhome container images";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      hello = pkgs.callPackage ./images/hello.nix { };
    in
    {
      packages.${system} = {
        inherit hello;
        default = hello;
      };

      devShells.${system}.default = pkgs.mkShell {
        packages = [ pkgs.skopeo ];
      };

      formatter.${system} = pkgs.nixfmt-tree;
    };
}
