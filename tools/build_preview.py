"""Build the desktop test lab (Preview/testlabor) from the project's real rule data.

Writes the data files the page fetches when hosted, and a single-file copy that opens by double-click and
works offline: Preview/Omen-Testlabor.html. Rule data, styles, scripts, fonts and the stage image are embedded;
the single file references nothing outside itself. Also writes Preview/buehne/bestand.js with the inventory
numbers for the presentation page. Python standard library only.
"""
from pathlib import Path
import base64, json, mimetypes, re, sys

ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'tools'))
from prepare_data import search_rules, SHARDS

def lines(values):
    """A JSON array with one record per line, so the file stays readable and diffable."""
    return '[\n'+',\n'.join(json.dumps(v,ensure_ascii=False) for v in values)+'\n]\n'

M=0xffffffff
def h64(text):
    """64-bit checksum from two 32-bit halves. Must match h64 in Preview/testlabor/index.html."""
    a=0x811c9dc5; b=0x9747b28c
    for c in text.encode('ascii'):
        a=((a^c)*0x01000193)&M
        b=((b^c)*0x85ebca6b)&M; b=((b<<13)|(b>>19))&M
    a^=a>>15; a=(a*0x2c1b3c6d)&M; a^=a>>12
    b^=b>>16; b=(b*0x297a2d39)&M; b^=b>>15
    return f'{a:08x}{b:08x}'

def psl_rules(text):
    """Public suffix rules as checksums; '!' marks an exception, '*' a wildcard rule."""
    rules=[]
    for line in text.splitlines():
        line=line.strip()
        if not line or line.startswith('//'): continue
        marker='!' if line.startswith('!') else '*.' if line.startswith('*.') else ''
        rules.append(marker[:1]+h64(line[len(marker):].encode('idna').decode().lower()))
    return rules

MIME={'.woff2':'font/woff2','.webp':'image/webp','.png':'image/png','.svg':'image/svg+xml'}
def data_uri(path):
    kind=MIME.get(path.suffix.lower()) or mimetypes.guess_type(path.name)[0] or 'application/octet-stream'
    return f'data:{kind};base64,'+base64.b64encode(path.read_bytes()).decode('ascii')

def inline_css(path):
    """Stylesheet text with every url(...) replaced by the embedded file."""
    def embed(match):
        target=match.group(2)
        if target.startswith(('data:','#')): return match.group(0)
        return 'url("'+data_uri((path.parent/target).resolve())+'")'
    return re.sub(r'url\(\s*(["\']?)([^"\')]+)\1\s*\)',embed,path.read_text(encoding='utf8'))

def inline_assets(page, base):
    """Embed local stylesheets, scripts and images so the page needs no neighbouring files and no network."""
    def style(match): return '<style>\n'+inline_css((base/match.group(1)).resolve())+'\n</style>'
    page=re.sub(r'<link rel="stylesheet" href="([^"]+)">',style,page)
    def script(match):
        code=(base/match.group(1)).resolve().read_text(encoding='utf8')
        return '<script>\n'+code.replace('</','<\\/')+'\n</script>'
    page=re.sub(r'<script src="([^"]+)"></script>',script,page)
    def image(match): return match.group(1)+data_uri((base/match.group(2)).resolve())+'"'
    page=re.sub(r'(<img\b[^>]*?\bsrc=")(?!data:)([^"]+)"',image,page)
    return page

def assert_self_contained(page):
    """The single file must work offline: no network address and no neighbouring file may be loaded."""
    loaded=re.findall(r'(?:src|href)="([^"#][^"]*)"',page)+re.findall(r'url\(\s*["\']?([^"\')]+)',page)
    foreign=[v for v in loaded if not v.startswith(('data:','#','index.html'))]
    if foreign: raise ValueError('single file still loads: '+', '.join(sorted(set(foreign))[:8]))
    if re.search(r'@import|fonts\.googleapis|fonts\.gstatic',page): raise ValueError('single file refers to a network font')

NOTICE='''<!--
  Omen Testlabor als Einzeldatei: öffnet per Doppelklick und lädt nichts nach. Erzeugt von tools/build_preview.py
  aus Preview/testlabor/index.html und Preview/buehne/; Änderungen gehören dorthin.
  Eingebettete Schriften unter der SIL Open Font License 1.1 (Lizenztexte: Preview/buehne/schriften/OFL-*.txt):
  Sofia Sans, Sofia Sans Semi Condensed: Copyright 2019 The Sofia Sans Project Authors (https://github.com/lettersoup/Sofia-Sans)
  IBM Plex Mono: Copyright 2017 IBM Corp.
-->
'''

def main():
    lab=ROOT/'Preview/testlabor'; data=lab/'data'; data.mkdir(parents=True,exist_ok=True)
    domains=(ROOT/'DataAudit/baseline-domains.txt').read_text(encoding='utf8').split()
    if domains!=sorted(domains): raise ValueError('baseline-domains.txt must be sorted; the page derives each rule slot from the position')
    search=[rule['trigger']['url-filter'] for rule in search_rules()]
    psl=psl_rules((ROOT/'Omen/Resources/Data/public_suffix_list.dat').read_text(encoding='utf8'))
    # The list ships as checksums in the order of the sorted domains: every address can be checked against the
    # real baseline, but the page carries no readable directory of the blocked sites.
    hashes=[h64(d) for d in domains]
    if len(set(hashes))!=len(hashes): raise ValueError('checksum collision; change the hash')
    for old in ('domains.json','psl.json'):
        if (data/old).exists(): (data/old).unlink()
    (data/'domain-hashes.json').write_text(lines(hashes),encoding='utf8')
    (data/'search-rules.json').write_text(lines(search),encoding='utf8')
    (data/'suffix-hashes.json').write_text(lines(psl),encoding='utf8')
    # Inventory for the presentation page: what the project resources hold, not a count of requests or blocks.
    size=-(-len(domains)//SHARDS)
    bestand={'domains':len(domains),'suchregeln':len(search),'teile':[min(size,len(domains)-i*size) for i in range(SHARDS)]}
    (ROOT/'Preview/buehne/bestand.js').write_text('/* Erzeugt von tools/build_preview.py aus DataAudit/baseline-domains.txt und den Suchregeln. */\n'
        'window.OMEN_BESTAND = '+json.dumps(bestand)+';\n',encoding='utf8')
    page=(lab/'index.html').read_text(encoding='utf8')
    marker='<!--OMEN_INLINE_DATA-->'
    if page.count(marker)!=1: raise ValueError('inline marker missing')
    inline=json.dumps({'domains':hashes,'search':search,'psl':psl},ensure_ascii=False,separators=(',',':')).replace('</','<\\/')
    single=ROOT/'Preview/Omen-Testlabor.html'
    built=inline_assets(page,lab).replace(marker,'<script>window.OMEN_INLINE='+inline+';</script>')
    built=built.replace('href="../index.html"','href="index.html"')      # the single file sits next to the presentation page
    if not built.startswith('<!DOCTYPE html>\n'): raise ValueError('page must start with the doctype')
    built=built.replace('<!DOCTYPE html>\n','<!DOCTYPE html>\n'+NOTICE,1)
    assert_self_contained(built)
    single.write_text(built,encoding='utf8')
    print(f'Test lab: {len(domains)} domains, {len(search)} search rules, {len(psl)} suffix rules; single file {single.stat().st_size/1e6:.2f} MB, self-contained')

if __name__=='__main__':main()
