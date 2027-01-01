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
