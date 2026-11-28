"""Inspect redirect response headers only. Never download provider page bodies/media.
Public HTTPS hosts only; failed/blocked requests remain explicitly unresolved.
"""
import concurrent.futures, ipaddress, json, socket, urllib.error, urllib.request
from pathlib import Path
from urllib.parse import urlsplit, urljoin

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl): return None

def resolve(row):
    start=row['url']; current=start.replace('http://','https://',1); chain=[]; opener=urllib.request.build_opener(NoRedirect)
    try:
        for _ in range(6):
            parts=urlsplit(current)
            if parts.scheme!='https' or not parts.hostname or parts.username: raise ValueError('non-HTTPS or invalid redirect')
            for addr in socket.getaddrinfo(parts.hostname,443):
                if not ipaddress.ip_address(addr[4][0]).is_global: raise ValueError('non-public destination')
            request=urllib.request.Request(current,method='HEAD',headers={'User-Agent':'OmenPersonalBlocklistAudit/1.0'})
            try:
                with opener.open(request,timeout=10) as response:
                    chain.append({'url':current,'status':response.status})
                    return start,{'targetDomain':parts.hostname.removeprefix('www.'),'chain':chain,'unresolved':False}
            except urllib.error.HTTPError as error:
                chain.append({'url':current,'status':error.code})
                if error.code in (301,302,303,307,308) and error.headers.get('Location'):
                    current=urljoin(current,error.headers['Location']); continue
                raise
        raise ValueError('redirect hop limit')
    except Exception as error: return start,{'chain':chain,'unresolved':True,'reason':str(error)}

if __name__=='__main__':
    root=Path(__file__).resolve().parents[1]; report=json.loads((root/'DataAudit/directory-audit.json').read_text(encoding='utf8'))
    hosts={'awejmp.com','g2fame.com','tckcandy.com','fhgte.com','skyprivate.click'}
    rows=[r for r in report['entries'] if r['linkHost'] in hosts or r['linkHost'].startswith(('join.','landing.','enter.','natour.','go.'))]
    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool: result=dict(pool.map(resolve,rows))
    (root/'DataAudit/redirect-resolution.json').write_text(json.dumps(result,indent=2),encoding='utf8')
    print(json.dumps({'checked':len(result),'resolved':sum(not x['unresolved'] for x in result.values()),'unresolved':sum(x['unresolved'] for x in result.values())}))
