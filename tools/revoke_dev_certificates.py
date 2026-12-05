"""Revoke the team's development certificates through the App Store Connect API.

Every signed cloud build runs on a fresh machine, and Xcode creates a new development certificate there.
Apple allows only a few per account; once the limit is reached the build fails with
"Your account has reached the maximum number of certificates". This script removes the development
certificates before a build, so Xcode can create a new one.

It touches development certificates only. Distribution certificates, which sign the TestFlight and App Store
builds, are never listed and never revoked. Builds already uploaded to TestFlight keep working.
A build installed straight on a device with a development certificate stops opening once that certificate is revoked.

Usage: python3 tools/revoke_dev_certificates.py KEY_ID ISSUER_ID path/to/AuthKey.p8
Needs only the Python standard library and the openssl command line tool.
"""
import base64, json, subprocess, sys, time, urllib.error, urllib.request

API = 'https://api.appstoreconnect.apple.com/v1'
TYPES = ('DEVELOPMENT', 'IOS_DEVELOPMENT')

def b64(data):
    return base64.urlsafe_b64encode(data).rstrip(b'=').decode()

def raw_signature(der):
    """An ES256 token carries r and s as two 32-byte numbers; openssl returns them wrapped in DER."""
    def number(at):
        if der[at] != 0x02: raise ValueError('unexpected signature format')
        size = der[at + 1]
        value = der[at + 2:at + 2 + size].lstrip(b'\x00')
        return value.rjust(32, b'\x00'), at + 2 + size
    if der[0] != 0x30: raise ValueError('unexpected signature format')
    start = 2 if der[1] < 0x80 else 2 + (der[1] & 0x7F)
    r, after = number(start)
    s, _ = number(after)
    return r + s

def token(key_id, issuer, key_path):
    header = b64(json.dumps({'alg': 'ES256', 'kid': key_id, 'typ': 'JWT'}).encode())
    now = int(time.time())
    claims = b64(json.dumps({'iss': issuer, 'iat': now, 'exp': now + 600, 'aud': 'appstoreconnect-v1'}).encode())
    signing = (header + '.' + claims).encode()
    der = subprocess.run(['openssl', 'dgst', '-sha256', '-sign', key_path], input=signing, capture_output=True, check=True).stdout
    return header + '.' + claims + '.' + b64(raw_signature(der))

def call(method, url, bearer):
    request = urllib.request.Request(url, method=method, headers={'Authorization': 'Bearer ' + bearer})
    with urllib.request.urlopen(request, timeout=60) as response:
        body = response.read()
    return json.loads(body) if body else {}

def main(key_id, issuer, key_path):
    bearer = token(key_id, issuer, key_path)
    listing = call('GET', API + '/certificates?limit=200&filter%5BcertificateType%5D=' + ','.join(TYPES), bearer)
    found = [c for c in listing.get('data', []) if c.get('attributes', {}).get('certificateType') in TYPES]
    print('Entwicklungszertifikate gefunden:', len(found))
    for certificate in found:
        name = certificate.get('attributes', {}).get('displayName') or certificate['id']
        try:
            call('DELETE', API + '/certificates/' + certificate['id'], bearer)
            print('Widerrufen:', name)
        except urllib.error.HTTPError as error:
            print('Nicht widerrufen:', name, error.code)
    return 0

if __name__ == '__main__':
    if len(sys.argv) != 4:
        print(__doc__); sys.exit(2)
    try:
        sys.exit(main(*sys.argv[1:]))
    except urllib.error.HTTPError as error:
        print('App Store Connect hat abgelehnt:', error.code, error.read().decode(errors='replace')[:400]); sys.exit(1)
