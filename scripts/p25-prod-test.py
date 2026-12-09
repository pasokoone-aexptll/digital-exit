#!/usr/bin/env python3
"""本番接続なし。APNs 配置と確認スクリプトの秘密・確認・後始末を検証。"""
import contextlib
import importlib.util
import io
import os
from pathlib import Path
import stat
import sys
import tempfile
import unittest
from unittest.mock import patch
sys.path.insert(0,str(Path(__file__).parent/'prod'))
import common

def load(name):
    spec=importlib.util.spec_from_file_location(name,Path(__file__).parent/'prod'/f'{name}.py')
    module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module);return module
apns=load('apns-secrets'); push=load('test-push')

class ProductionPushTests(unittest.TestCase):
    def test_validation(self):
        for key,key_id,team in [('bad','A'*10,'B'*10),('-----BEGIN PRIVATE KEY-----\nYQ==\n-----END PRIVATE KEY-----\n','bad','B'*10)]:
            with self.assertRaises(ValueError): apns.contents(key,key_id,team)
    def test_secret_file_and_confirmation(self):
        key='-----BEGIN PRIVATE KEY-----\nYQ==\n-----END PRIVATE KEY-----\n'
        with tempfile.TemporaryDirectory() as tmp:
            directory=Path(tmp);(directory/'key.p8').write_text(key)
            output=io.StringIO();calls=[]
            with patch.object(apns,'DIRECTORY',directory),patch.object(common,'hidden',side_effect=['A'*10,'B'*10]),patch.object(common,'project_ref',return_value='x'*20),patch.object(common,'confirm',side_effect=lambda _:calls.append('confirm')),patch.object(common,'cli',side_effect=lambda *a,**kw:calls.append('cli')),contextlib.redirect_stdout(output):
                apns.main()
            self.assertEqual(calls,['confirm','cli'])
            self.assertEqual(stat.S_IMODE((directory/'.env').stat().st_mode),0o600)
            self.assertIn('APNS_PRIVATE_KEY=',(directory/'.env').read_text())
            self.assertNotIn('YQ==',output.getvalue())
    def test_decline_never_contacts_remote(self):
        with tempfile.TemporaryDirectory() as tmp:
            directory=Path(tmp);(directory/'key.p8').write_text('-----BEGIN PRIVATE KEY-----\nYQ==\n-----END PRIVATE KEY-----\n')
            with patch.object(apns,'DIRECTORY',directory),patch.object(common,'hidden',side_effect=['A'*10,'B'*10]),patch.object(common,'project_ref',return_value='x'*20),patch.object(common,'confirm',side_effect=ValueError()),patch.object(common,'cli') as cli,contextlib.redirect_stdout(io.StringIO()):
                with self.assertRaises(ValueError): apns.main()
                cli.assert_not_called()
    def test_test_notice_cleanup_on_interrupt(self):
        calls=[]
        def sql(statement,url):
            calls.append(statement)
            if 'select m.id' in statement:return '00000000-0000-4000-8000-000000000001'
            if 'select count(*) from private.push_devices' in statement:return '1'
            if 'select json_build_object' in statement:raise KeyboardInterrupt()
            return ''
        with patch.object(common,'project_ref',return_value='x'*20),patch.object(common,'db_url',return_value='fixture'),patch.object(common,'hidden',return_value='fixture@example.test'),patch.object(common,'confirm'),patch.object(common,'sql',side_effect=sql),contextlib.redirect_stdout(io.StringIO()):
            with self.assertRaises(KeyboardInterrupt):push.main()
        self.assertIn('delete from private.push_outbox where id=',calls[-1])
        self.assertIn('delete from private.notifications where id=',calls[-1])
        self.assertNotIn('insert into private.reports','\n'.join(calls))
        self.assertNotIn('insert into private.pins','\n'.join(calls))
    def test_production_copy_excludes_secrets(self):
        with tempfile.TemporaryDirectory() as tmp,patch.object(common,'WORK',Path(tmp)):
            common.generate()
            self.assertFalse((Path(tmp)/'supabase/functions/.secrets').exists())

if __name__=='__main__':unittest.main()
