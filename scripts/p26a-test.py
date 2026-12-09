#!/usr/bin/env python3
"""P-26a: 外部接続・署名なしの配布設定の試験。"""
import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import plistlib
import re
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT/'scripts/prod'))
spec = importlib.util.spec_from_file_location('testflight', ROOT/'scripts/prod/upload-testflight.py')
m = importlib.util.module_from_spec(spec)
spec.loader.exec_module(m)


class TestFlightTests(unittest.TestCase):
    def test_four_usage_strings_match_spec(self):
        info = plistlib.loads((ROOT/'app/Config/Info.plist').read_bytes())
        localized = dict(re.findall(r'"([^"]+)" = "([^"]+)";', (ROOT/'app/DigitalExit/ja.lproj/InfoPlist.strings').read_text()))
        source = dict(re.findall(r'\| `(txt.plist.[^`]+)` \| ([^|]+) \|', (ROOT/'spec/05-screens.md').read_text()))
        for key in ('NSLocationWhenInUseUsageDescription', 'NSCameraUsageDescription',
                    'NSPhotoLibraryUsageDescription', 'NFCReaderUsageDescription'):
            self.assertEqual(localized[key], source[info[key]])

    def test_icon_composer_resource(self):
        icon = ROOT/'app/DigitalExit/AppIcon.icon'
        data = json.loads((icon/'icon.json').read_text())
        layers = [layer for group in data['groups'] for layer in group['layers']]
        self.assertTrue(layers)
        for layer in layers:
            self.assertTrue((icon/'Assets'/layer['image-name']).is_file())
        project = (ROOT/'app/DigitalExit.xcodeproj/project.pbxproj').read_text()
        self.assertEqual(project.count('ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon;'), 2)
        self.assertIn('lastKnownFileType = folder.iconcomposer; path = AppIcon.icon;', project)
        self.assertRegex(project, r'isa = PBXResourcesBuildPhase;[^\n]+B026A0000000000000000002')

    @unittest.skipUnless(os.environ.get('P26A_BUILT_APP'), 'Release 成果物を指定したときに検証')
    def test_built_release_icon(self):
        app = Path(os.environ['P26A_BUILT_APP'])
        info = plistlib.loads((app/'Info.plist').read_bytes())
        primary = info['CFBundleIcons']['CFBundlePrimaryIcon']
        self.assertEqual(primary['CFBundleIconName'], 'AppIcon')
        self.assertTrue((app/'Assets.car').is_file())
        self.assertTrue(primary['CFBundleIconFiles'])
        for name in primary['CFBundleIconFiles']:
            self.assertTrue(list(app.glob(name+'*.png')))

    def test_encryption_and_identity(self):
        info = plistlib.loads((ROOT/'app/Config/Info.plist').read_bytes())
        self.assertIs(info['ITSAppUsesNonExemptEncryption'], False)
        project = (ROOT/'app/DigitalExit.xcodeproj/project.pbxproj').read_text()
        self.assertEqual(project.count('MARKETING_VERSION = 1.0;'), 2)
        self.assertEqual(project.count('INFOPLIST_KEY_CFBundleDisplayName = "電信出口";'), 2)

    def test_release_push_source_and_settings(self):
        source = (ROOT/'app/DigitalExit/Core/Push.swift').read_text()
        self.assertRegex(source, r'#if DEBUG\s+"development"\s+#else\s+"production"\s+#endif')
        project = (ROOT/'app/DigitalExit.xcodeproj/project.pbxproj').read_text()
        release = next(line for line in project.splitlines() if 'APNS_ENVIRONMENT = production;' in line)
        self.assertIn('name = Release', release)
        self.assertNotIn('DEBUG ', release)
        data = [{'target': 'DigitalExit', 'buildSettings': dict(CONFIGURATION='Release', APNS_ENVIRONMENT='production')}]
        with contextlib.redirect_stdout(io.StringIO()):
            m.verify_settings(json.dumps(data))
        data[0]['buildSettings']['SWIFT_ACTIVE_COMPILATION_CONDITIONS'] = 'DEBUG'
        with self.assertRaises(ValueError):
            m.verify_settings(json.dumps(data))

    def test_archive_arguments(self):
        args = m.archive_arguments(Path('/tmp/build'), '20261201120000')
        for flag, value in {'-configuration': 'Release', '-destination': 'generic/platform=iOS',
                            '-xcconfig': str(m.CONFIG), '-archivePath': '/tmp/build/DigitalExit.xcarchive'}.items():
            self.assertEqual(args[args.index(flag)+1], value)
        self.assertIn('-allowProvisioningUpdates', args)
        self.assertIn('CURRENT_PROJECT_VERSION=20261201120000', args)
        self.assertIn('CODE_SIGN_STYLE=Automatic', args)
        self.assertEqual(args[-1], 'archive')

    def test_export_plists_and_commands(self):
        with tempfile.TemporaryDirectory() as d, patch.object(m, 'run') as run:
            folder = Path(d)
            for destination in ('export', 'upload'):
                m.export(folder, destination)
                options = plistlib.loads((folder/(destination+'-ExportOptions.plist')).read_bytes())
                self.assertEqual(options, dict(method='app-store-connect', destination=destination,
                    signingStyle='automatic', manageAppVersionAndBuildNumber=False,
                    testFlightInternalTestingOnly=True, uploadSymbols=True))
                args = run.call_args.args[0]
                self.assertIn('-exportArchive', args)
                self.assertEqual(args[args.index('-exportPath')+1], str(folder/destination))

    def test_app_store_export_is_not_internal_only(self):
        options = m.export_options('export', for_app_store=True)
        self.assertIs(options['testFlightInternalTestingOnly'], False)
        with tempfile.TemporaryDirectory() as d, patch.object(m, 'run'):
            m.export(Path(d), 'export', for_app_store=True)
            saved = plistlib.loads((Path(d)/'export-ExportOptions.plist').read_bytes())
            self.assertIs(saved['testFlightInternalTestingOnly'], False)

    def test_tag_entitlement(self):
        data = plistlib.loads((ROOT/'app/Config/DigitalExit.entitlements').read_bytes())
        self.assertEqual(data[m.NFC], ['TAG'])

    def test_reject_legacy_entitlements(self):
        for formats in ([], ['NDEF'], ['TAG', 'NDEF']):
            with self.subTest(formats=formats), patch.object(m, 'run', return_value=plistlib.dumps(
                    {m.NFC: formats, 'aps-environment': 'production'})):
                with self.assertRaises(ValueError):
                    m.inspect_app(Path('/tmp/app'), '検査')

    def test_entitlements_inspection(self):
        with patch.object(m, 'run', return_value=plistlib.dumps({m.NFC: ['TAG'], 'aps-environment': 'production'})), contextlib.redirect_stdout(io.StringIO()) as output:
            self.assertEqual(m.inspect_app(Path('/tmp/app'), '検査'), 'production')
            self.assertIn('production', output.getvalue())
        with patch.object(m, 'run', return_value=plistlib.dumps({'aps-environment': 'production'})):
            with self.assertRaises(ValueError):
                m.inspect_app(Path('/tmp/app'), '検査')

    def test_upload_confirmation_and_export_only(self):
        folder = ROOT/'.build/P-26a/test'
        for upload in (False, True):
            events = []
            with patch.object(m, 'export', side_effect=lambda f, d: events.append(d)), patch.object(m, 'inspect_ipa', return_value='production'), patch.object(m.common, 'confirm', side_effect=lambda _: events.append('confirm')), contextlib.redirect_stdout(io.StringIO()):
                m.finish(folder, upload)
            self.assertEqual(events, ['export', 'confirm', 'upload'] if upload else ['export'])

    def test_confirmation_rejection_never_uploads(self):
        with patch.object(m, 'export') as export, patch.object(m, 'inspect_ipa', return_value='production'), patch.object(m.common, 'confirm', side_effect=ValueError), contextlib.redirect_stdout(io.StringIO()):
            with self.assertRaises(ValueError):
                m.finish(ROOT/'.build/P-26a/test', True)
            self.assertEqual(export.call_count, 1)

    def test_development_ipa_never_uploads(self):
        with patch.object(m, 'export') as export, patch.object(m, 'inspect_ipa', return_value='development'), patch.object(m.common, 'confirm') as confirm, contextlib.redirect_stdout(io.StringIO()):
            with self.assertRaises(ValueError):
                m.finish(ROOT/'.build/P-26a/test', True)
            confirm.assert_not_called()
            self.assertEqual(export.call_count, 1)

    def test_existing_configuration_is_reused(self):
        with tempfile.TemporaryDirectory() as d, patch.object(m, 'CONFIG', Path(d)/'Production.xcconfig'), patch.object(m, 'run') as run:
            m.CONFIG.write_text('existing')
            m.ensure_configuration()
            self.assertEqual(m.CONFIG.read_text(), 'existing')
            run.assert_not_called()

    def test_new_configuration_is_private(self):
        with tempfile.TemporaryDirectory() as d, patch.object(m, 'CONFIG', Path(d)/'Production.xcconfig'), patch.object(m, 'WORK', Path(d)), patch.object(m.common, 'project_ref', return_value='a'*20), patch.object(m.common, 'hidden', return_value='A'*10), patch.object(m, 'run', return_value=json.dumps([{'api_key':'sb_publishable_fixture'}]).encode()), contextlib.redirect_stdout(io.StringIO()) as output:
            m.ensure_configuration()
            self.assertEqual(m.CONFIG.stat().st_mode & 0o777, 0o600)
            self.assertIn('CODE_SIGN_STYLE = Automatic', m.CONFIG.read_text())
            self.assertEqual(output.getvalue(), '')

    def test_process_failure_does_not_print_diagnostics(self):
        with patch.object(m.subprocess, 'run', return_value=subprocess.CompletedProcess([], 1, b'private', b'private')), contextlib.redirect_stdout(io.StringIO()) as output:
            with self.assertRaises(ValueError) as error:
                m.run(['fixture'])
            self.assertNotIn('private', str(error.exception))
            self.assertEqual(output.getvalue(), '')


if __name__ == '__main__':
    unittest.main()
