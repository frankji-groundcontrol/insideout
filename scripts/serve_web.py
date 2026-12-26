#!/usr/bin/env python3
"""Serve a built web client on this machine only: serve_web.py DIR PORT.

What the nginx in client/Dockerfile does for a hosted copy, as far as a local one
needs it: a page address (/my-work) gets index.html, and nothing is kept by the
browser without asking, so a new build shows at once.
"""
import functools
import http.server
import os
import sys


class Handler(http.server.SimpleHTTPRequestHandler):
    extensions_map = {**http.server.SimpleHTTPRequestHandler.extensions_map, ".js": "text/javascript", ".wasm": "application/wasm"}

    def send_head(self):
        path = self.translate_path(self.path)
        # A page has no extension; a missing file (/x.js) stays a 404.
        if not os.path.isfile(path) and not os.path.splitext(path)[1]:
            self.path = "/index.html"
        return super().send_head()

    def end_headers(self):
        self.send_header("Cache-Control", "no-cache")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("X-Frame-Options", "DENY")
        super().end_headers()

    def log_message(self, *args):
        pass


if __name__ == "__main__":
    root, port = sys.argv[1], int(sys.argv[2])
    handler = functools.partial(Handler, directory=root)
    http.server.ThreadingHTTPServer(("127.0.0.1", port), handler).serve_forever()
