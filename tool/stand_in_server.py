#!/usr/bin/env python3
"""A stand-in for the test system, for walking the app on this computer.

  python3 tool/stand_in_server.py 8013

Everything is made up. It keeps a little state (an ID sent back, a photo sent,
a document checked) so a journey can be walked from one screen to the next, and
it writes each request it gets to stdout, so a walk shows what the app asked.
Point the look-at-it start file at it: ...gallery.dart  ?api=http://localhost:8013
"""
import base64, datetime, json, ssl, subprocess, sys, threading, os, tempfile
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PNG = base64.b64decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/'
    'iZk9HQAAAABJRU5ErkJggg==')
STATE = {'consented': False, 'id': 'SENT_BACK', 'waiting': [
    {'document_id': 'doc-1', 'employee_id': 'emp-1', 'employee_name': 'Zodwa Ngcobo',
     'document_type': 'NATIONAL_ID', 'check': 'MATCHES'},
    {'document_id': 'doc-2', 'employee_id': 'emp-2', 'employee_name': 'Sipho Dlamini',
     'document_type': 'BANK_CONFIRMATION', 'check': 'NEEDS_A_LOOK'}]}

def notice():
    return {'version': '1', 'title': 'Declaration and consent',
            'intro': 'Before you upload your documents, read and accept the following.',
            'terms': [{'icon': 'x', 'term': 'Your documents',
                       'text': 'Everything you upload is real and belongs to you.'}],
            'full': [{'heading': 'Who is responsible', 'text': 'Kestrel Freight is responsible.'}]}

class H(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def _send(self, code, body, ctype='application/json'):
        data = body if isinstance(body, bytes) else json.dumps(body).encode()
        self.send_response(code)
        self.send_header('Content-Type', ctype)
        self.send_header('Access-Control-Allow-Origin', '*')
        self.send_header('Access-Control-Allow-Headers', '*')
        self.send_header('Access-Control-Allow-Methods', '*')
        self.send_header('Content-Length', str(len(data)))
        self.end_headers(); self.wfile.write(data)
    def do_OPTIONS(self): self._send(204, b'')
    def _body(self):
        n = int(self.headers.get('Content-Length') or 0)
        raw = self.rfile.read(n) if n else b''
        try: return json.loads(raw) if raw else {}
        except Exception: return {}
    def handle_any(self, method):
        path = self.path.split('?')[0]
        body = self._body()
        print(method, self.path, flush=True)
        if path == '/storage' : return self._send(200, PNG if method == 'GET' else b'', 'image/png')
        if path == '/v1/me':
            return self._send(200, {'firstName': 'Zodwa', 'notice': notice(),
                                    'documentsDue': (datetime.date.today() + datetime.timedelta(days=22)).isoformat(),
                                    'consent': {'version': '1'} if STATE['consented'] else None})
        if path == '/v1/me/consent':
            STATE['consented'] = True; return self._send(201, {'version': '1'})
        if path == '/v1/me/documents':
            return self._send(200, {'documents': [
                {'type': 'NATIONAL_ID', 'required': True, 'state': STATE['id'],
                 'files': [] if STATE['id'] == 'NOT_UPLOADED' else [{'state': STATE['id'], **({'reason': 'The last one was too dark.'} if STATE['id'] == 'SENT_BACK' else {})}]},
                {'type': 'BANK_CONFIRMATION', 'required': True, 'state': 'ACCEPTED', 'files': [{'state': 'ACCEPTED'}]}]})
        if path == '/v1/me/documents/upload-url':
            port = self.server.server_address[1]
            STATE['id'] = 'WITH_HR'
            return self._send(200, {'url': f'https://localhost:{port + 1}/storage',
                                    'headers': {'Content-Type': body.get('contentType', 'image/jpeg')}})
        if path == '/v1/me/requests': return self._send(200, {'requests': []})
        if path == '/v1/verifications' and method == 'GET':
            return self._send(200, {'items': STATE['waiting'], 'count': len(STATE['waiting'])})
        if path.endswith('/review'):
            i = path.split('/')[3]
            STATE['waiting'] = [w for w in STATE['waiting'] if w['document_id'] != i]
            return self._send(200, {'hr_decision': 'ACCEPTED'})
        if path.endswith('/url') and path.startswith('/v1/documents/'):
            port = self.server.server_address[1]
            return self._send(200, {'url': f'https://localhost:{port + 1}/storage', 'file_name': 'id.png',
                                    'content_type': 'image/png', 'expires_in': 900})
        if path.startswith('/v1/verifications/'):
            return self._send(200, {'comparisons': [{'field': 'SURNAME', 'result': 'AGREES'},
                                                     {'field': 'ID_NUMBER', 'result': 'DIFFERS'}]})
        if path == '/v1/me/details':
            if method == 'PATCH': return self._send(200, {'version': 4})
            return self._send(200, {'me': {'first_name': 'Zodwa', 'last_name': 'Ngcobo', 'preferred_name': None,
                'status': 'ACTIVE', 'job_title': 'Dispatch Lead', 'phone': '082 555 0147',
                'address': '14 Bree Street, Cape Town', 'version': 3},
                'emergency_contacts': [{'name': 'Sizwe Mokoena', 'relationship': 'Brother', 'phone': '083 555 0192'}],
                'hidden': {'bank_account': {'held': True, 'last4': '2233'},
                           'id_number': {'held': True, 'last4': '0084'},
                           'tax_number': {'held': True, 'last4': '3210'}}})
        if path == '/v1/help-desk/home': return self._send(200, {'welcome': '', 'topics': [], 'often': []})
        if path == '/v1/help-desk/ask-form':
            return self._send(200, {'topics': [], 'none': {'readers': {'hr': True, 'names': []}, 'seen': 'x'}})
        if path == '/v1/help-desk/questions' and method == 'GET': return self._send(200, {'questions': [], 'more': False})
        if path == '/v1/help-desk/private-contacts': return self._send(200, {'people': [], 'outside': None})
        if path == '/v1/company': return self._send(200, {'name': 'Kestrel Freight'})
        if path == '/v1/company/modules': return self._send(200, {'modules': []})
        if path == '/v1/help-desk/today': return self._send(200, {'items': []})
        if path == '/v1/chats': return self._send(200, {'chats': [], 'items': []})
        print('  not answered:', method, path, flush=True)
        return self._send(404, {'error': 'Not found'})
    def do_GET(self): self.handle_any('GET')
    def do_POST(self): self.handle_any('POST')
    def do_PUT(self): self.handle_any('PUT')
    def do_PATCH(self): self.handle_any('PATCH')
    def do_DELETE(self): self.handle_any('DELETE')

if __name__ == '__main__':
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 8013
    # Signed links must be https, so storage answers on the next port with a
    # throwaway certificate (start the browser with certificate errors ignored).
    d = tempfile.mkdtemp()
    subprocess.run(['openssl', 'req', '-x509', '-newkey', 'rsa:2048', '-nodes', '-days', '1', '-subj',
                    '/CN=localhost', '-keyout', d + '/k.pem', '-out', d + '/c.pem'],
                   check=True, capture_output=True)
    tls = ThreadingHTTPServer(('127.0.0.1', port + 1), H)
    ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER); ctx.load_cert_chain(d + '/c.pem', d + '/k.pem')
    tls.socket = ctx.wrap_socket(tls.socket, server_side=True)
    threading.Thread(target=tls.serve_forever, daemon=True).start()
    ThreadingHTTPServer(('127.0.0.1', port), H).serve_forever()
