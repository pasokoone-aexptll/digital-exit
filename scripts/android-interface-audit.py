#!/usr/bin/env python3
"""Trace literal identifiers from Compose tag arguments, including branches and wrappers."""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts' / 'design'))
from interface_map import read_model  # noqa: E402

expected = {row['key'] for row in read_model(ROOT)['rows']}
paths = list((ROOT/'android/app/src/main/java').rglob('*.kt'))
catalog = next(path for path in paths if path.name == 'TextCatalog.kt').read_text()
words = set(re.findall(r'"(txt\.[\w.]+)" to ', catalog))
# Positions forwarded by the wrappers to Modifier.testTag.
positions = {'testTag': (0,), 'KButton': (0,), 'KText': (0,), 'ModePicker': (1,),
             'Stepper': (0,1,2,3), 'Toggle': (0,), 'Photo': (1,)}
pattern = re.compile(r'\b('+'|'.join(positions)+r')\s*\(')
tokens = re.compile(r'"(?:[^"\\]|\\.)*"|[(){}\[\],]')
found = set()
issues = []

def arguments(source, start):
    depth = 0
    begin = start
    for token in tokens.finditer(source, start):
        value = token.group()
        if value in ('(', '[', '{'):
            depth += 1
        elif depth == 0 and value in (')', ','):
            yield source[begin:token.start()].strip()
            begin = token.end()
            if value == ')':
                return
        elif value in (')', ']', '}'):
            depth -= 1

for path in paths:
    if path.name == 'TextCatalog.kt':
        continue
    source = re.sub(r'(?m)^\s*//.*$|/\*.*?\*/', '', path.read_text(), flags=re.S)
    for call in pattern.finditer(source):
        if source[max(0,call.start()-4):call.start()] == 'fun ':
            continue
        fields = list(arguments(source,call.end()))
        for index in positions[call[1]]:
            arg = fields[index]
            if arg == 'null':
                continue
            if arg in {'tag','minus','plus','value','expand'}:
                if call[1]=='KButton' and arg=='tag':
                    # Age selector is constructed from (value, identifier, text key).
                    found.update(re.findall(r'Triple\("[^"]+",\s*"([^"]+)",\s*"txt\.consent\.',source))
                continue
            keys = re.findall(r'"([a-z][a-z0-9_]*(?:\.[a-z0-9_]+)+)"', arg)
            # Text keys compared in a when selector are not tags.
            keys = [key for key in keys if not key.startswith('txt.')]
            if not keys or '$' in arg:
                issues.append((path.name,'unresolved tag',arg[:90]))
            found.update(keys)
    for match in re.finditer(r'"([^"\n]*[ぁ-んァ-ヶ一-龯][^"\n]*)"',source):
        text = match[1]
        if not re.search(r'(?:mapOf\(|\.replaceFirst\()$',source[:match.start()]) or '（'+text.strip('（）')+'）' not in catalog:
            issues.append((path.name,'inline Japanese',text))
    for key in re.findall(r'"(txt\.[a-z0-9_]+(?:\.[a-z0-9_]+)+)"',source):
        variants = {
            'txt.pin.duration_': ('15m','30m','1h','3h','6h','12h','24h'),
            'txt.op.sticker_state_': ('registered','verified_locked','installed','published','suspended','replaced'),
        }
        if key in variants and all(key+suffix in words for suffix in variants[key]):
            continue
        if key not in words:
            issues.append((path.name,'missing text key',key))
    if re.search(r'\b(?:Log\.\w+|println|printStackTrace|Timber\.\w+)\s*\(',source):
        issues.append((path.name,'log call requires privacy review'))
missing = expected-found
extra = found-expected
print(f'spec={len(expected)} matched={len(found & expected)} missing={len(missing)} extra={len(extra)}')
if missing: print('missing:',sorted(missing))
if extra: print('extra:',sorted(extra))
for issue in issues: print(issue)
print(f'catalog={len(words)} issues={len(issues)}')
sys.exit(int(bool(missing or extra or issues)))
