#!/usr/bin/env python3
"""P-02 の認証や表に依存しないアプリ単体テスト実行器。"""
import os
from pathlib import Path
import subprocess
import sys
ROOT = Path(__file__).resolve().parent.parent
result = subprocess.run(['xcodebuild', 'test', '-quiet', '-project', 'app/DigitalExit.xcodeproj',
    '-scheme', 'DigitalExit', '-destination', os.environ.get('SIMULATOR_DESTINATION',
    'platform=iOS Simulator,name=iPhone 16 Pro,OS=latest'), '-derivedDataPath', os.environ.get('TASK_BUILD_DIR', str(ROOT/'.build/P-25')),
    'CODE_SIGNING_ALLOWED=YES', 'CODE_SIGN_IDENTITY=-', *sys.argv[1:]], cwd=ROOT)
sys.exit(result.returncode)
