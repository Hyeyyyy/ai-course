"""Owner-only deployment QA. Keeps the Sites service credential in memory."""
import getpass
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.error import HTTPError
from urllib.request import Request, urlopen

ORIGIN = 'https://med-helper-week15.sweet-slug-3831.chatgpt.site'
token = getpass.getpass('Sites QA credential (hidden): ')

class Preview(BaseHTTPRequestHandler):
    def do_GET(self):
        self.forward()

    def do_POST(self):
        self.forward()

    def forward(self):
        if self.path.startswith('//'):
            self.send_error(400)
            return
        body = self.rfile.read(int(self.headers.get('Content-Length', '0'))) if self.command == 'POST' else None
        headers = {'OAI-Sites-Authorization': 'Bearer ' + token}
        if body is not None:
            headers.update({'Origin': ORIGIN, 'Content-Type': 'application/json'})
        request = Request(ORIGIN + self.path, data=body, headers=headers, method=self.command)
        try:
            response = urlopen(request, timeout=125)
        except HTTPError as error:
            response = error
        except Exception:
            self.send_error(502)
            return
        with response:
            payload = response.read()
            self.send_response(response.status)
            self.send_header('Content-Type', response.headers.get('Content-Type', 'application/octet-stream'))
            self.send_header('Content-Length', str(len(payload)))
            self.send_header('Cache-Control', 'no-store')
            self.end_headers()
            self.wfile.write(payload)

    def log_message(self, *_args):
        pass

for resource in ['/', '/flutter_bootstrap.js', '/main.dart.js', '/manifest.json']:
    with urlopen(Request(ORIGIN + resource, headers={'OAI-Sites-Authorization': 'Bearer ' + token}), timeout=30) as response:
        print(resource, response.status, response.headers.get('Content-Type'), flush=True)
print('Deployed-site QA preview: http://127.0.0.1:8815', flush=True)
ThreadingHTTPServer(('127.0.0.1', 8815), Preview).serve_forever()
