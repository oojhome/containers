{
  pkgs,
  imageName,
  imageRepository,
}:
pkgs.dockerTools.buildImage {
  name = imageRepository;
  tag = "latest";
  created = "1970-01-01T00:00:00Z";

  copyToRoot = pkgs.buildEnv {
    name = "${imageName}-root";
    paths = [ pkgs.python3 ];
    pathsToLink = [ "/bin" ];
  };

  config = {
    Cmd = [
      "/bin/python3"
      "-c"
      ''
        import http.server
        import socketserver

        class Handler(http.server.BaseHTTPRequestHandler):
            def do_GET(self):
                self.send_response(200)
                self.send_header("Content-Type", "text/plain")
                self.end_headers()
                self.wfile.write(b"hello from oojhome\n")

            def log_message(self, *args):
                pass

        socketserver.TCPServer(("", 8080), Handler).serve_forever()
      ''
    ];
    ExposedPorts = {
      "8080/tcp" = { };
    };
  };
}
