"""Alle Browser-Abläufe nacheinander: Testlabor und Präsentation bei 1440 und 390 Pixeln, mit Touch,
reduzierter Bewegung, offline und ohne 3D-Renderer; dazu die Abläufe aus v1.1. Am Ende steht eine Übersicht.
Aufruf: python3 Tests/browser/alle.py"""
import subprocess, sys, time
from pathlib import Path
HERE = Path(__file__).resolve().parent
LAEUFE = [
    ('ablauf_testlabor.py', ['1440', '900']),
    ('ablauf_testlabor.py', ['390', '844', 'touch']),
    ('ablauf_testlabor.py', ['390', '844', 'touch', 'reduziert']),
    ('ablauf_testlabor.py', ['1440', '900', 'reduziert', 'offline']),
    ('ablauf_testlabor.py', ['1440', '900', 'ohnegl']),
    ('ablauf_testlabor.py', ['390', '844', 'touch', 'ohnegl', 'offline']),
    ('ablauf_v11.py', ['1440', '900']),
    ('ablauf_v11.py', ['390', '844', 'touch', 'offline']),
    ('ablauf_praesentation.py', ['1440', '900']),
    ('ablauf_praesentation.py', ['390', '844', 'touch', 'reduziert', 'offline']),
    ('ablauf_praesentation.py', ['1440', '900', 'ohnegl']),
]
zeilen = []; fehler = 0; start = time.time()
for skript, argumente in LAEUFE:
    lauf = subprocess.run([sys.executable, str(HERE / skript), *argumente], capture_output=True, text=True)
    ausgabe = [z for z in lauf.stdout.splitlines() if z.strip()]
    ergebnis = next((z for z in reversed(ausgabe) if z.startswith('== ') and 'bestanden' in z), 'kein Ergebnis: ' + (lauf.stderr.strip().splitlines() or ['?'])[-1])
    if lauf.returncode != 0: fehler += 1
    zeilen.append('%-26s %-36s %s' % (skript, ' '.join(argumente), ergebnis[3:] if ergebnis.startswith('== ') else ergebnis))
    for z in ausgabe:
        if 'FEHL' in z: zeilen.append('    ' + z.strip())
    print(zeilen[-1] if 'FEHL' not in zeilen[-1] else '\n'.join(zeilen[-3:]), flush=True)
print('\n%d Läufe, %d mit Fehlern, %.0f Sekunden' % (len(LAEUFE), fehler, time.time() - start))
sys.exit(1 if fehler else 0)
