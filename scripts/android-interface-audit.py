#!/usr/bin/env python3
"""Compare Android's literal Compose identifiers with spec/05's item table."""
from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / 'scripts' / 'design'))
from interface_map import read_model  # noqa: E402

expected = {row['key'] for row in read_model(ROOT)['rows']}
source = '\n'.join(path.read_text() for path in (ROOT / 'android/app/src/main/java').rglob('*.kt'))
literal = set(re.findall(r'(?:KText|KButton)\("([^"$]+)"', source))
literal |= set(re.findall(r'\.testTag\("([^"$]+)"', source))
missing = sorted(expected - literal)
extra = sorted(literal - expected)
print(f'spec items={len(expected)} literal Android tags={len(literal)} matched={len(expected & literal)}')
print(f'not matched={len(missing)} extra literal tags={len(extra)}')
print('sample not matched:', ', '.join(missing[:20]))
print('dynamic tags require an emulator semantics audit and are not counted here')
inline = re.findall(r'(?:Text|KButton|KText|contentDescription\s*=)\s*\(?\s*"[^"\n]*[ぁ-んァ-ヶ一-龯][^"\n]*"', source)
print(f'Japanese literals at direct UI call sites={len(inline)} (indirect strings require review)')
sys.exit(1 if missing or extra or inline else 0)
