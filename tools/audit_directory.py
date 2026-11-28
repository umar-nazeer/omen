"""Read public directory HTML only. Never download images, scripts or provider pages.
No ranked list or editorial descriptions are retained in the report.
"""
import argparse, hashlib, json, time, urllib.request, urllib.error
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import urlsplit, urljoin, parse_qs
from urllib.robotparser import RobotFileParser
from xml.etree import ElementTree

ROOT = 'https://toppornsites.com/'

class DirectoryParser(HTMLParser):
    def __init__(self):
        super().__init__(); self.rows=[]; self.links=set(); self.current=None
        self.heading=None; self.category=''; self.categories=set()
    def handle_starttag(self, tag, attrs):
        a=dict(attrs)
        if tag=='h2': self.heading=[]
        if tag=='a':
            href=a.get('href',''); self.links.add(href)
            if 'bookmark-link' in a.get('class','').split():
                self.current={'name':'','url':href,'category':self.category,'id':a.get('data-bookmark-id','')}
    def handle_data(self, value):
        if self.current is not None: self.current['name']+=value
        if self.heading is not None: self.heading.append(value)
    def handle_endtag(self, tag):
        if tag=='h2' and self.heading is not None:
            self.category=' '.join(''.join(self.heading).split()); self.categories.add(self.category); self.heading=None
        if tag=='a' and self.current is not None:
            self.current['name']=' '.join(self.current['name'].split()); self.rows.append(self.current); self.current=None

def get(url):
    request=urllib.request.Request(url,headers={'User-Agent':'OmenPersonalBlocklistAudit/1.0'})
    with urllib.request.urlopen(request,timeout=25) as response:
        data=response.read(3_000_001)
        if len(data)>3_000_000: raise ValueError('HTML size limit')
        return data.decode('utf-8'),response.geturl(),response.status

def audit(work, output):
    work=Path(work); output=Path(output); output.mkdir(parents=True,exist_ok=True)
    robot=RobotFileParser(); robot.parse((work/'robots.txt').read_text().splitlines())
    urls={ROOT}
    urls.update(n.text for n in ElementTree.parse(work/'groups.xml').findall('.//{*}loc'))
    pages=[]; records={}; categories=set(); additional=set()
    for i,url in enumerate(sorted(urls)):
        if not robot.can_fetch('OmenPersonalBlocklistAudit',url):
            pages.append({'url':url,'status':'robots-disallowed'}); continue
        try:
            if url==ROOT: html=(work/'directory.html').read_text(encoding='utf-8'); final=url; status=200
            else: html,final,status=get(url)
            parser=DirectoryParser(); parser.feed(html)
            categories.update(parser.categories)
            pages.append({'url':url,'finalURL':final,'status':status,'entries':len(parser.rows),'sha256':hashlib.sha256(html.encode()).hexdigest()})
            for row in parser.rows:
                key=(row['name'],row['url'])
                saved=records.setdefault(key,{'name':row['name'],'url':row['url'],'categories':set(),'pages':set(),'id':row['id']})
                saved['categories'].add(row['category']); saved['pages'].add(url)
            for link in parser.links:
                absolute=urljoin(url,link); parts=urlsplit(absolute)
                if parts.netloc in ('toppornsites.com','www.toppornsites.com') and '/page/' in parts.path: additional.add(absolute)
        except Exception as error: pages.append({'url':url,'status':'unavailable','error':str(error)})
        time.sleep(.15)
    rows=[]
    for r in records.values():
        r['categories']=sorted(r['categories']); r['pages']=sorted(r['pages'])
        r['linkHost']=(urlsplit(r['url']).hostname or '').lower().removeprefix('www.')
        rows.append(r)
    report={'source':ROOT,'retrievedDate':'2026-10-31','pages':pages,'categories':sorted(categories),
            'additionalPaginationURLs':sorted(additional),'entries':sorted(rows,key=lambda x:(x['name'].lower(),x['url'])),
            'legal':'No open data licence found. Factual private audit only; directory-only candidates are not automatically shipped as licensed production data.'}
    (output/'directory-audit.json').write_text(json.dumps(report,indent=2,ensure_ascii=False),encoding='utf-8')
    print(json.dumps({'pages':len(pages),'failed':sum(x['status']!=200 for x in pages),'entries':len(rows),'pagination':len(additional)}))

if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--work',required=True);p.add_argument('--output',required=True);a=p.parse_args();audit(a.work,a.output)
