{
  pkgs,
  imageName,
  imageRepository,
}:
let
  server = pkgs.writers.writePython3Bin "hello-server" { } ./hello/server.py;
in
pkgs.dockerTools.buildImage {
  name = imageRepository;

  copyToRoot = pkgs.buildEnv {
    name = "${imageName}-root";
    paths = [ server ];
    pathsToLink = [ "/bin" ];
  };

  config = {
    Cmd = [ "/bin/hello-server" ];
    User = "65534:65534";
    ExposedPorts = {
      "8080/tcp" = { };
    };
  };
}
