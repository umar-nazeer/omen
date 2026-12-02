"""Deterministic, offline build of the licensed local baseline and Safari rules.
Python standard library only. Fails instead of truncating or accepting partial input.
"""
import argparse, csv, hashlib, json, re, shutil
from pathlib import Path
from urllib.parse import urlsplit

REQUIRED = {'pornhub.com','xnxx.com','xhamster.com','xvideos.com','youporn.com','redtube.com','toppornsites.com'}
SHARED = {'reddit.com','redd.it','x.com','twitter.com','youtube.com','youtu.be','google.com','bing.com',
          'facebook.com','instagram.com','tiktok.com','t.me','telegram.org','discord.com','discord.gg',
          'onlyfans.com','fansly.com','patreon.com','github.com','github.io','wordpress.com','blogspot.com',
          'tumblr.com','pinterest.com','amazon.com','wikipedia.org','wikimedia.org','menshealth.com',
          'plannedparenthood.org','nhs.uk','healthline.com','bit.ly','tinyurl.com','linktr.ee','awejmp.com','g2fame.com'}

def covers(parent, child): return child == parent or child.endswith('.'+parent)

class Normalizer:
    def __init__(self, psl='com\norg\nnet\nuk\nco.uk\nch\nde\n'):
        self.exact=set();self.wild=set();self.exceptions=set()
        for line in psl.splitlines():
            line=line.strip()
            if not line or line.startswith('//'): continue
            marker='!' if line.startswith('!') else '*.' if line.startswith('*.') else ''
            value=line[len(marker):].encode('idna').decode().lower()
            (self.exceptions if marker=='!' else self.wild if marker=='*.' else self.exact).add(value)
    def normalize(self, value):
        value=value.strip()
        if not value or len(value.encode())>4096 or any(c.isspace() or ord(c)<32 for c in value) or '\\' in value or '*' in value: raise ValueError('invalid input')
        u=urlsplit(value if '://' in value else 'https://'+value)
        if u.scheme.lower() not in ('http','https') or u.username is not None or u.password is not None or not u.hostname: raise ValueError('invalid URL')
        if u.port is not None and not 1<=u.port<=65535: raise ValueError('invalid port')
        host=u.hostname.encode('idna').decode().lower().removesuffix('.')
        if host.startswith('www.'):
            remainder=host[4:]
            if '.' in remainder and remainder not in self.exact and '.'.join(remainder.split('.')[1:]) not in self.wild:
                host=remainder
        labels=host.split('.')
        if len(host)>253 or len(labels)<2 or labels[-1].isdigit(): raise ValueError('not a domain')
        if any(not re.fullmatch(r'[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?',s) for s in labels): raise ValueError('invalid label')
        if host not in self.exceptions and (host in self.exact or '.'.join(labels[1:]) in self.wild): raise ValueError('public suffix')
        return host

def parse_domains(text, normalizer, minimum=1000):
    result=set(); excluded=[]
    for number,line in enumerate(text.splitlines(),1):
        line=line.strip()
        if not line or line.startswith('#'): continue
        if any(c in line for c in '/:@?#'): raise ValueError(f'invalid source line {number}')
        domain=normalizer.normalize(line)
        tenant_hosts={'blogspot.com','wordpress.com','tumblr.com','github.io'}
        if any(domain==p or (p not in tenant_hosts and covers(p,domain)) for p in SHARED): excluded.append(domain)
        else: result.add(domain)
    if len(result)<minimum: raise ValueError('empty or implausibly small update')
    return result,excluded

# One optional prefix group covers subdomains and user info; the domain boundary stays mandatory.
# Must stay identical to SafariRuleCompiler.pattern in Omen/Core/Blocklist.swift.
def pattern(domain): return '^https?://([^/?#]*[.@])?'+domain.replace('.','\\.')+'\\.?([:/?#].*)?$'

SHARDS = 3
PERSONAL = 'personal'
# The last list slot carries the casino list; the pornography list uses the slots before it.
CASINO = str(SHARDS)
REQUIRED_CASINO = {'bet365.com','pokerstars.com','bwin.com','stake.com','tipico.de'}
# Words inside a host name. Chosen to be unambiguous: no "bet", "slot" or "wett", which sit inside ordinary words.
CASINO_HOST_WORDS = ('casino kasino onlinecasino sportwetten roulette blackjack jackpot poker bookmaker '
                     'betting gambling gluecksspiel spielautomat slotmachine').split()
VENUE_HOST_WORDS = ('bordell stripclub strip-club striptease tabledance lapdance laufhaus saunaclub sauna-club '
                    'fkkclub fkk-club sexclub sex-club swingerclub sexkino sexshop sexkontakt sexkontakte sextreff '
                    'sexdate sexanzeigen erotikstudio erotikmassage escort escorts callgirl callgirls porn').split()
def host_word_rule(word):
    # Any http(s) address whose host contains the word. The host ends at the first slash, question mark or hash.
    return {'trigger': {'url-filter': '^https?://[^/?#]*' + word}, 'action': {'type': 'block'}}
NEUTRAL = {'trigger': {'url-filter': '^https?://omen-disabled\\.invalid/'}, 'action': {'type': 'block'}}
def slots(shards=SHARDS): return [str(i) for i in range(1, shards+1)] + [PERSONAL]

# Search endpoints as (host and path, query parameter). WebKit rejects alternation, so every variant is its own entry.
SEARCH_ENDPOINTS = [
    (r'(www\.)?google\.[a-z]+(\.[a-z]+)?/search', 'q'),
    (r'(www\.)?bing\.com/([a-z]+/)?search', 'q'),
    (r'([a-z]+\.)?duckduckgo\.com/([a-z]+/?)?', 'q'),
    (r'([a-z]+\.)?search\.yahoo\.com/search', 'p'),
    (r'search\.brave\.com/[a-z]+', 'q'),
    (r'(www\.)?ecosia\.org/[a-z]+', 'q'),
    (r'(www\.)?startpage\.com/[a-z/]+', 'q'),
    (r'(www\.)?startpage\.com/[a-z/]+', 'query'),
    (r'(www\.)?qwant\.com/', 'q'),
    (r'(www\.)?yandex\.[a-z]+(\.[a-z]+)?/search/?', 'text'),
]
SEARCH_WORDS = ('porn porno pornos pornography pornografie pornographie pornografisch '
                'pornovideo pornovideos pornofilm pornofilme pornobild pornobilder '
                'pornofoto pornofotos sexvideo sexvideos sexfilm sexfilme sexbilder '
                'sexcam sexcams camsex sexchat pornsite pornsites pornhub xvideos '
                'xnxx xhamster youporn redtube '
                # Unambiguous additions. Plain "sex" stays out: it would also block education and health searches.
                'xxx hentai nudes milf milfs blowjob camgirl camgirls rule34 pornstar pornstars '
                'nacktbilder nacktfotos nacktvideos sexfotos onlyfans '
                # Casino and venues: the same filter covers gambling, brothels, strip clubs and escort offers.
                'casino kasino onlinecasino casinos sportwetten roulette blackjack poker gambling gluecksspiel '
                'bordell bordelle stripclub stripclubs striptease tabledance laufhaus saunaclub sexclub '
                'swingerclub escort escorts callgirl callgirls erotikmassage sexkino').split()
SEARCH_PHRASES = ['adult webcam', 'adult webcams', 'adult livecam', 'adult cams',
                  'sex cam', 'sex cams', 'sex videos', 'sex bilder', 'sex fotos',
                  'nude webcam', 'nude livecam', 'nackt cam', 'nackt webcam',
                  'nackte frauen', 'nackte girls', 'naked girls', 'naked women', 'nude girls', 'nude women',
                  'online casino', 'sport wetten', 'strip club', 'sauna club', 'fkk club', 'sex club',
                  'erotische massage', 'erotik massage']

def search_rules():
    # Match the query parameter of search endpoints, never arbitrary pages or URL fragments.
    terms = SEARCH_WORDS + ['omen-suchfiltertest'] + [phrase.replace(' ', separator) for phrase in SEARCH_PHRASES
                     for separator in [r'[+_-]', '%20']]
    rules = []
    for endpoint, parameter in SEARCH_ENDPOINTS:
        query = '^https?://' + endpoint + r'\?([^#]*&)?' + parameter + '='
        for term in terms:
            # Two optional prefixes handle both form encodings without regex alternation.
            expression = query + r'([^&#]*[+._-])?([^&#]*%20)?' + term + r'([^a-z0-9].*)?$'
            rules.append({'trigger': {'url-filter': expression}, 'action': {'type': 'block'}})
    return rules + [host_word_rule(word) for word in VENUE_HOST_WORDS]

def casino_rules(domains):
    """Rules of the casino slot: one per listed domain, then the host words."""
    return [block(d) for d in sorted(set(domains))] + [host_word_rule(word) for word in CASINO_HOST_WORDS]

def compile_rules(domains, limit=150000, search=()):
    domains=set(domains)
    if len(domains)+len(search)>limit: raise ValueError('Safari capacity exceeded; no truncation')
    return [{'trigger':{'url-filter':pattern(x)},'action':{'type':'block'}} for x in sorted(domains)]+list(search)

def block(domain): return {'trigger':{'url-filter':pattern(domain)},'action':{'type':'block'}}

def plan_rules(domains, personal=(), search=(), shards=SHARDS, limit=150000, casino=None):
    """Mirror of RulePlanner.plan: the baseline in equal contiguous parts, personal domains and search rules apart.
    With casino rules the last list slot carries them and the baseline uses the slots before it."""
    parts=shards if casino is None else max(1,shards-1)
    base=set(domains); ordered=sorted(base); size=max(1,-(-len(ordered)//parts))
    if size>limit or (casino is not None and len(casino)>limit): raise ValueError('Safari capacity exceeded; no truncation')
    result={}
    for index in range(parts):
        part=[block(d) for d in ordered[index*size:(index+1)*size]]
        result[str(index+1)]=part or [NEUTRAL]
    if casino is not None: result[str(shards)]=list(casino) or [NEUTRAL]
    own=[block(d) for d in sorted(set(personal)-base)]+list(search)
    if len(own)>limit: raise ValueError('Safari capacity exceeded; no truncation')
    result[PERSONAL]=own or [NEUTRAL]
    return result

def casino_domains(project, normalizer):
    """Casino list bundled with the project: parsed like the baseline, shared platforms left out."""
    source=(Path(project)/'Omen/Resources/Data/hagezi-gambling-source.txt').read_bytes()
    domains=set()
    for line in source.decode('utf8').splitlines():
        line=line.strip()
        if not line or line.startswith('#') or any(c in line for c in '/:@?#'): continue
        # The source also lists whole public suffixes and a few malformed names; those are left out, never widened.
        try: domain=normalizer.normalize(line)
        except (ValueError, UnicodeError): continue
        if any(covers(p,domain) for p in SHARED): continue
        domains.add(domain)
    if len(domains)<1000: raise ValueError('empty or implausibly small casino list')
    if not REQUIRED_CASINO.issubset(domains): raise ValueError('required casino domains missing')
    return domains,source

def write_casino(project, domains, baseline):
    """casino.json for the app: the domains (without those the baseline already blocks) and the host-word rules."""
    # A domain that carries one of the host words is already blocked by that word's rule: no second rule for it.
    own=sorted(d for d in set(domains)-set(baseline) if not any(word in d for word in CASINO_HOST_WORDS))
    record={'domains':own,'rules':[host_word_rule(word) for word in CASINO_HOST_WORDS],'listed':len(set(domains))}
    (Path(project)/'Omen/Resources/Data/casino.json').write_text(json.dumps(record,separators=(',',':')),encoding='utf8')
    return casino_rules(own)

def write_rule_files(project, baseline, search, casino=None):
    """One bundled fallback file per Safari extension. Returns manifest details."""
    folder=Path(project)/'ContentBlocker'; details={}
    old=folder/'baseline-rules.json'
    if old.exists(): old.unlink()
    for slot,rules in plan_rules(baseline, search=search, casino=casino).items():
        data=json.dumps(rules,separators=(',',':')).encode('utf8')
        (folder/f'rules-{slot}.json').write_bytes(data)
        details[slot]={'rules':len(rules),'bytes':len(data),'sha256':sha(data)}
    return details

def preserve_update(old, new, personal, approve_removals=False):
    if not new: raise ValueError('empty update')
    return (set(new) if approve_removals else set(old)|set(new)),list(personal)

def sha(data): return hashlib.sha256(data).hexdigest()

def build(work, project):
    work=Path(work);project=Path(project);data=project/'Omen/Resources/Data';data.mkdir(parents=True,exist_ok=True)
    (project/'DataAudit').mkdir(exist_ok=True)
    source=(work/'hagezi-pinned.txt').read_bytes();psl=(work/'public_suffix_list.dat').read_text(encoding='utf-8')
    normalizer=Normalizer(psl); domains,excluded=parse_domains(source.decode('utf8'),normalizer)
    if not (REQUIRED-{'toppornsites.com'}).issubset(domains): raise ValueError('required domains missing')
    baseline=domains|REQUIRED
    revision=json.loads((work/'hagezi-commit.json').read_text())[0]['sha']
    record={'domains':sorted(domains),'retrievedAt':'2026-10-31T12:00:00Z','sourceVersion':revision,
            'sourceSHA256':sha(source),'retainedDomains':[]}
    # Exact retrieval timestamp comes from download evidence, not the workstation time zone.
    retrieval=work/'retrieval.json'
    if retrieval.exists(): record['retrievedAt']=json.loads(retrieval.read_text())['retrievedAt']
    (data/'baseline.json').write_text(json.dumps(record,separators=(',',':')),encoding='utf8')
    # Kept for audits and tests only; the app bundle carries baseline.json.
    (project/'DataAudit/baseline-domains.txt').write_text('\n'.join(sorted(baseline))+'\n',encoding='utf8')
    (data/'shared-platforms.txt').write_text('\n'.join(sorted(SHARED))+'\n',encoding='utf8')
    (data/'hagezi-source.txt').write_bytes(source)
    for src,dst in [('hagezi-pinned-license.txt','hagezi-license.txt'),('public_suffix_list.dat','public_suffix_list.dat'),('MPL-2.0.txt','MPL-2.0.txt')]:
        shutil.copyfile(work/src,data/dst)
    (project/'DataAudit').mkdir(exist_ok=True)
    search=search_rules()
    (data/'search-rules.json').write_text(json.dumps(search,separators=(',',':')),encoding='utf8')
    rules=compile_rules(baseline, search=search)
    gambling,_=casino_domains(project,normalizer)
    rule_files=write_rule_files(project, baseline, search, write_casino(project,gambling,baseline))
    manifest={'retrievedAt':record['retrievedAt'],'source':'https://github.com/hagezi/dns-blocklists',
              'sourceURL':f'https://raw.githubusercontent.com/hagezi/dns-blocklists/{revision}/wildcard/nsfw-onlydomains.txt',
              'revision':revision,'licence':'GPL-3.0','rawSHA256':sha(source),'rawDomainLines':sum(bool(x.strip()) and not x.lstrip().startswith('#') for x in source.decode().splitlines()),
              'uniqueSourceDomainsAfterExclusions':len(domains),'baselineUniqueDomains':len(baseline),'safariRules':len(rules),
              'searchRules':len(search),'ruleFiles':rule_files,
              'excludedSharedPlatformDomains':sorted(set(excluded)),'requiredDomains':sorted(REQUIRED),
              'pslSource':'https://publicsuffix.org/list/public_suffix_list.dat','pslSHA256':sha((work/'public_suffix_list.dat').read_bytes()),
              'pslLicence':'MPL-2.0','scope':'Safari website rules; native app selection separately uses Family Controls; no iPhone verification'}
    (data/'source-manifest.json').write_text(json.dumps(manifest,indent=2),encoding='utf8')
    audit_path=project/'DataAudit/directory-audit.json'
    if audit_path.exists():
        audit=json.loads(audit_path.read_text(encoding='utf8')); rows=[]
        mapping_path=project/'DataAudit/redirect-resolution.json'
        mapping=json.loads(mapping_path.read_text()) if mapping_path.exists() else {}
        nonporn={'menshealth.com','avn.com','adameve.com','americansexdolls.com','rosetoy.net','rosetoyofficial-us.com','rosetoy.com','yourdoll.com','joylovedolls.com','realsexdoll.com','perfectdoll.de'}
        for row in audit['entries']:
            host=normalizer.normalize(row['url']); resolution=mapping.get(row['url'],{})
            target=resolution.get('targetDomain',host)
            covered=next((d for d in (target,'.'.join(target.split('.')[1:]),'.'.join(target.split('.')[2:])) if d and d in baseline),'')
            if any(covers(x,target) for x in SHARED): status='shared_platform_or_redirect_excluded'
            elif target in nonporn: status='commerce_or_editorial_not_classified_as_porn'
            elif resolution.get('unresolved'): status='redirect_unresolved'
            elif covered: status='covered_by_licensed_baseline'
            else: status='directory_only_not_licensed_for_bundling'
            rows.append({'provider':row['name'],'link_domain':host,'target_domain':target,'status':status,'covered_by':covered,
                         'source':row['pages'][0],'categories':'; '.join(row['categories'])})
        with (project/'DataAudit/provider-coverage.csv').open('w',encoding='utf-8-sig',newline='') as f:
            w=csv.DictWriter(f,fieldnames=list(rows[0]));w.writeheader();w.writerows(rows)
        manifest['directoryCoverage']={s:sum(r['status']==s for r in rows) for s in sorted(set(r['status'] for r in rows))}
        (data/'source-manifest.json').write_text(json.dumps(manifest,indent=2),encoding='utf8')
    print(json.dumps({k:v for k,v in manifest.items() if k != 'excludedSharedPlatformDomains'},indent=2))

def regenerate(project):
    """Rebuild rule files, search rules and manifest from the source snapshot already inside the project.
    Use after changing the rule format, the search terms or the number of extensions; no download needed."""
    project=Path(project);data=project/'Omen/Resources/Data'
    manifest=json.loads((data/'source-manifest.json').read_text(encoding='utf8'))
    source=(data/'hagezi-source.txt').read_bytes()
    if sha(source)!=manifest['rawSHA256']: raise ValueError('bundled source does not match its manifest')
    normalizer=Normalizer((data/'public_suffix_list.dat').read_text(encoding='utf-8'))
    domains,_=parse_domains(source.decode('utf8'),normalizer)
    if not (REQUIRED-{'toppornsites.com'}).issubset(domains): raise ValueError('required domains missing')
    baseline=domains|REQUIRED
    stored=json.loads((data/'baseline.json').read_text(encoding='utf8'))
    if set(stored['domains'])!=domains: raise ValueError('baseline.json does not match the bundled source')
    (project/'DataAudit').mkdir(exist_ok=True)
    (project/'DataAudit/baseline-domains.txt').write_text('\n'.join(sorted(baseline))+'\n',encoding='utf8')
    old=data/'baseline-domains.txt'
    if old.exists(): old.unlink()
    search=search_rules()
    (data/'search-rules.json').write_text(json.dumps(search,separators=(',',':')),encoding='utf8')
    gambling,gambling_source=casino_domains(project,normalizer)
    casino=write_casino(project,gambling,baseline)
    manifest['casino']={'source':'https://github.com/hagezi/dns-blocklists','file':'wildcard/gambling.mini-onlydomains.txt',
                        'licence':'GPL-3.0','rawSHA256':sha(gambling_source),'domains':len(gambling),'rules':len(casino),
                        'hostWords':CASINO_HOST_WORDS,'venueHostWords':VENUE_HOST_WORDS}
    manifest['safariRules']=len(baseline)+len(search)+len(casino)
    manifest['searchRules']=len(search)
    manifest['ruleFiles']=write_rule_files(project, baseline, search, casino)
    manifest['scope']='Safari website rules in several extensions; Screen Time adds Apple\'s web filter and app shields; no iPhone verification'
    (data/'source-manifest.json').write_text(json.dumps(manifest,indent=2),encoding='utf8')
    print(json.dumps({k:manifest[k] for k in ('baselineUniqueDomains','safariRules','searchRules','ruleFiles')},indent=2))

if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--work');p.add_argument('--project',required=True);a=p.parse_args()
    build(a.work,a.project) if a.work else regenerate(a.project)
