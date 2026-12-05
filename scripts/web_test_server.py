"""Serves a web export for scripts/test_web.sh, and creates Ultravox calls for its tests.

POST /api/calls is forwarded to the Ultravox API with ULTRAVOX_API_KEY added here, as a game's
server would, so the browser never has the key.

Usage: python3 scripts/web_test_server.py PORT DIRECTORY
"""

import functools
import http.server
import os
import sys
import urllib.error
import urllib.request

_ULTRAVOX_CALLS_URL = "https://api.ultravox.ai/api/calls"
_CALLS_PATH = "/api/calls"


class _Handler(http.server.SimpleHTTPRequestHandler):
    def do_POST(self) -> None:
        if self.path != _CALLS_PATH:
            self.send_error(404)
            return
        body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
        request = urllib.request.Request(
            _ULTRAVOX_CALLS_URL,
            data=body,
            method="POST",
            headers={"X-API-Key": os.environ["ULTRAVOX_API_KEY"], "Content-Type": "application/json"},
        )
        try:
            with urllib.request.urlopen(request, timeout=30) as response:
                status, response_body = response.status, response.read()
        except urllib.error.HTTPError as e:
            status, response_body = e.code, e.read()
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(response_body)))
        self.end_headers()
        self.wfile.write(response_body)

    def log_message(self, format: str, *args: object) -> None:
        pass


def main() -> None:
    port, directory = int(sys.argv[1]), sys.argv[2]
    handler = functools.partial(_Handler, directory=directory)
    http.server.ThreadingHTTPServer(("127.0.0.1", port), handler).serve_forever()


if __name__ == "__main__":
    main()
