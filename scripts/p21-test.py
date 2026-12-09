#!/usr/bin/env python3
"""P-21。リモートにつながず、設定・中断・秘密・HTTP 契約を検証。"""
import contextlib
import io
import json
from pathlib import Path
import stat
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).parent/'prod'))
import common
import deploy
import verify


class ProductionTests(unittest.TestCase):
    def test_auth_preserved(self):
        before = common.read_jsonc(common.ROOT/'backend/supabase/config.jsonc')['auth']
        after = common.config()['auth']
        for key in before:
            if key not in ('site_url', 'additional_redirect_urls', 'rate_limit', 'email'):
                self.assertEqual(before[key], after[key])
        for key in before['email']:
            self.assertEqual(before['email'][key], after['email'][key])
        self.assertEqual(after['rate_limit'], dict(before['rate_limit'], email_sent=common.EMAIL_LIMIT))

    def test_production_config(self):
        c = common.config()
        self.assertEqual(c['auth']['site_url'], common.SITE)
        self.assertEqual(c['auth']['additional_redirect_urls'], [])
        self.assertEqual(c['auth']['email']['smtp'], common.SMTP)
        self.assertFalse(c['functions']['maintenance']['verify_jwt'])
        self.assertEqual(set(c), {'project_id', 'auth', 'functions'})

    def test_generation(self):
        with tempfile.TemporaryDirectory() as temp, patch.object(common, 'WORK', Path(temp)):
            common.generate()
            c = json.loads((Path(temp)/'supabase/config.jsonc').read_text())
            for template in c['auth']['email']['template'].values():
                self.assertTrue((Path(temp)/template['content_path']).is_file())
            self.assertFalse((Path(temp)/'supabase/seed.sql').exists())
            self.assertTrue(list((Path(temp)/'supabase/migrations').glob('*p02*')))

    def test_ref_reject(self):
        for value in ('a'*19, 'A'*20, '../bad', 'a'*20+'\n'):
            with self.assertRaises(ValueError):
                common.project_ref(value)

    def test_db_destination(self):
        ref = 'a'*20
        valid = 'postgresql://postgres:synthetic@db.'+ref+'.supabase.co:5432/postgres'
        with patch.object(common, 'hidden', return_value=valid):
            self.assertEqual(common.db_url(ref), valid+'?sslmode=require')
        with patch.object(common, 'hidden', return_value=valid.replace('synthetic', 'a$b')):
            self.assertIn('a%24b@', common.db_url(ref))
        for url in (valid.replace(ref, 'b'*20), valid.replace('5432', '6543'), valid+'?sslmode=disable'):
            with patch.object(common, 'hidden', return_value=url), self.assertRaises(ValueError):
                common.db_url(ref)

    def test_session_pooler_destination(self):
        ref = 'a'*20
        valid = f'postgresql://postgres.{ref}:synthetic@aws-1-ap-northeast-1.pooler.supabase.com:5432/postgres'
        for url in (valid, valid.replace('aws-1-', 'aws-0-'), valid.replace('postgresql:', 'postgres:')):
            with self.subTest(url=url), patch.object(common, 'hidden', return_value=url):
                self.assertEqual(common.db_url(ref), url+'?sslmode=require')
        for url in (valid.replace(ref, 'b'*20), valid.replace('5432', '6543'),
                    valid.replace(':5432', ''), valid.replace('postgres.'+ref, 'postgres'),
                    valid.replace('.com', '.com.invalid'), valid.replace('aws-1-', 'evil-'),
                    valid.replace('pooler.supabase.com', 'supabase.com'),
                    valid.replace('/postgres', '/other'), valid+'?sslmode=disable', valid+'#extra'):
            with self.subTest(url=url), patch.object(common, 'hidden', return_value=url), self.assertRaises(ValueError):
                common.db_url(ref)

    def test_diagnostic_redaction(self):
        url = 'postgresql://postgres:synthetic%24value@db.invalid:5432/postgres'
        unsafe = ['synthetic%24value', 'synthetic$value', 'sb_secret_synthetic',
                  'sbp_synthetic', 're_synthetic', 'eyJsynthetic.payload.signature',
                  'person@example.invalid', 'password = unknown', 'token = unknown',
                  'LINE 1: SELECT confidential', 'DETAIL: confidential',
                  '  confidential', 'unrecognized-private-content']
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            common.preview('connection refused\n'+url+'\n'+'\n'.join(unsafe), (url,), diagnostics=True)
        self.assertIn('connection refused', out.getvalue())
        for value in unsafe + [url, 'confidential']:
            self.assertNotIn(value, out.getvalue())

    def test_cli_failure_diagnostic(self):
        with patch.object(common.subprocess, 'run') as run, contextlib.redirect_stdout(io.StringIO()) as out:
            run.return_value.returncode = 1
            run.return_value.stderr = 'connection refused synthetic-input\nAPI_KEY=private-value'
            with self.assertRaises(ValueError):
                common.cli('config', 'push', env={'RESEND_API_KEY':'synthetic-input'})
        self.assertIn('connection refused', out.getvalue())
        self.assertNotIn('synthetic-input', out.getvalue())
        self.assertNotIn('private-value', out.getvalue())

    def test_sql_failure_diagnostic(self):
        loader = common.loader_module()
        with patch.object(common, 'loader_module', return_value=loader), patch.object(loader.subprocess, 'run') as run, contextlib.redirect_stdout(io.StringIO()) as out:
            run.return_value.returncode = 1
            run.return_value.stderr = 'connection refused\nLINE 1: private-content'
            with self.assertRaises(ValueError):
                common.sql('synthetic-statement', 'synthetic-uri')
        self.assertIn('connection refused', out.getvalue())
        self.assertNotIn('private-content', out.getvalue())

    def test_loader_failure_diagnostic(self):
        loader = common.loader_module()
        with patch.object(loader.subprocess, 'run') as run, contextlib.redirect_stdout(io.StringIO()) as out:
            run.return_value.returncode = 1
            run.return_value.stderr = 'network is unreachable\nDETAIL: private-content'
            with self.assertRaises(ValueError):
                loader.database_sql('synthetic-statement', 'synthetic-uri')
        self.assertIn('network is unreachable', out.getvalue())
        self.assertNotIn('private-content', out.getvalue())

    def test_confirm_default_no(self):
        with patch('builtins.input', return_value=''), self.assertRaises(ValueError):
            common.confirm('test')

    def test_redaction(self):
        out = io.StringIO()
        with contextlib.redirect_stdout(out):
            common.preview('smtp_pass = old-value\n"pass": "other-value"\nnew-value\nemail_sent = 100', ['new-value'])
        for value in ('old-value', 'other-value', 'new-value'):
            self.assertNotIn(value, out.getvalue())
        self.assertIn('email_sent', out.getvalue())

    def test_secret_file_removed_on_error(self):
        with tempfile.TemporaryDirectory() as temp, patch.object(deploy, 'WORK', Path(temp)), patch.object(deploy, 'sql', return_value=''), patch.object(deploy, 'confirm'):
            def fail(*args, **kwargs):
                path = Path(args[-1])
                self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600)
                values = path.read_text()
                self.assertNotIn('APNS_', values)
                self.assertIn('MAINTENANCE_DB_URL=', values)
                raise ValueError('synthetic')
            with patch.object(deploy, 'cli', side_effect=fail), self.assertRaises(ValueError):
                deploy.set_secrets('a'*20, 'synthetic')
            self.assertEqual(list(Path(temp).iterdir()), [])

    def test_secret_reused(self):
        with tempfile.TemporaryDirectory() as temp, patch.object(deploy, 'WORK', Path(temp)), patch.object(deploy, 'sql', return_value='abcd'), patch.object(deploy, 'confirm'), patch.object(deploy, 'cli'):
            self.assertEqual(deploy.set_secrets('a'*20, 'synthetic'), 'abcd')

    def test_resume_seven_syncs(self):
        calls = []
        with tempfile.TemporaryDirectory() as temp:
            source = Path(temp) / 'backend/supabase/filter_words.local.txt'
            source.parent.mkdir(parents=True)
            source.write_text('synthetic\n')
            with patch.object(deploy, 'ROOT', Path(temp)), patch.object(sys, 'argv', ['deploy.py','--step','7','--ref','a'*20]), patch.object(deploy, 'generate'), patch.object(deploy, 'cli'), patch.object(deploy, 'db_url', return_value='synthetic'), patch.object(deploy, 'set_secrets', side_effect=lambda *a: calls.append(6) or 'abcd'), patch.object(deploy, 'confirm'), patch.object(deploy, 'sql', side_effect=lambda *a: calls.append(7)), patch('subprocess.run') as run, contextlib.redirect_stdout(io.StringIO()):
                run.return_value.returncode = 0
                deploy.main()
        self.assertEqual(calls, [6,7])

    def test_public_key_only(self):
        self.assertEqual(verify.public_key([{'type':'secret','api_key':'synthetic'}, {'type':'publishable','api_key':'sb_publishable_synthetic'}]), 'sb_publishable_synthetic')
        with self.assertRaises(ValueError):
            verify.public_key([{'type':'secret','api_key':'synthetic'}])

    def test_login_contract_and_logout(self):
        calls = []
        def request(base, key, path, body=None, token=None):
            calls.append((path,body))
            if path == '/auth/v1/verify':
                return {'access_token':'synthetic'}
            return {'server_time':'2026-12-01T00:00:00.000Z','status':'unregistered'}
        with patch.object(verify,'hidden',side_effect=['synthetic', '0'*common.config()['auth']['email']['otp_length']]), patch.object(verify,'confirm'), patch.object(verify,'request',side_effect=request), contextlib.redirect_stdout(io.StringIO()) as out:
            verify.login_checks('a'*20,'synthetic')
        self.assertEqual(calls[0][1], {'email':'synthetic','create_user':True})
        self.assertEqual(calls[1][1]['type'], 'email')
        self.assertEqual([x[1]['operation'] for x in calls[2:4]], ['time','account_access'])
        self.assertIn('logout',calls[-1][0])
        self.assertNotIn('synthetic',out.getvalue())

    def test_docker_fallback_no_secret_args(self):
        loader = common.loader_module()
        uri = 'postgresql://postgres:synthetic%24value@db.invalid:5432/postgres?sslmode=require'
        with patch.object(loader.shutil, 'which', return_value=None), patch.object(loader.subprocess, 'run') as run:
            run.return_value.returncode = 0
            run.return_value.stdout = '1'
            self.assertEqual(loader.database_sql('select 1;', uri), '1')
            args, kwargs = run.call_args
            self.assertNotIn(uri, str(args))
            self.assertNotIn(uri, str(kwargs['env']))
            self.assertEqual(kwargs['input'], uri+'\nselect 1;')
            self.assertIn('exec psql -X -qAt -v ON_ERROR_STOP=1 -d "$PGDATABASE"', args[0][-1])

    def test_local_psql_uri_environment(self):
        loader = common.loader_module()
        for sslmode in ('require', 'disable'):
            with self.subTest(sslmode=sslmode), patch.object(loader.shutil, 'which', return_value='/usr/bin/psql'), patch.object(loader.subprocess, 'run') as run:
                run.return_value.returncode = 0
                run.return_value.stdout = '1'
                uri = 'postgresql://postgres%2Etest:synthetic%24%2B%25value@db.invalid:5432/post%67res?sslmode='+sslmode
                self.assertEqual(loader.database_sql('select 1;', uri), '1')
                args, kwargs = run.call_args
                self.assertEqual(args[0], ['psql', '-X', '-qAt', '-v', 'ON_ERROR_STOP=1'])
                self.assertEqual(kwargs['input'], 'select 1;')
                expected = dict(PGHOST='db.invalid', PGPORT='5432', PGUSER='postgres.test',
                                PGPASSWORD='synthetic$+%value', PGDATABASE='postgres', PGSSLMODE=sslmode)
                for key, value in expected.items():
                    self.assertEqual(kwargs['env'][key], value)
                self.assertNotIn(uri, str(kwargs['env']))

    def test_docker_uri_local_database(self):
        loader = common.loader_module()
        # 手元専用の既定値。既存の PGOPTIONS のログ設定が可能な管理ユーザーを使う。
        # 本番・リモートの接続情報は読まない。
        uri = 'postgresql://supabase_admin:postgres@host.docker.internal:56322/postgres?sslmode=disable'
        with patch.object(loader.shutil, 'which', return_value=None):
            self.assertEqual(loader.database_sql('select 1;', uri), '1')

    def test_cron_failure_rejected(self):
        result = dict(policy=1,policy_history=1,filter_words=1,invite_generation=1,invite_generation_1=1,streets=2,streets_without_area=2,maintenance_secret=1,maintenance_url=1,
                      cron=[dict(name=n,schedule=s,active=True,succeeded=True,finished=True,recent=True) for n,s in verify.JOBS.items()])
        with patch.object(verify,'sql',side_effect=lambda *a: json.dumps(result)), contextlib.redirect_stdout(io.StringIO()):
            verify.database_checks('a'*20,'synthetic')
            result['cron'][0]['succeeded'] = False
            with self.assertRaises(ValueError):
                verify.database_checks('a'*20,'synthetic')


if __name__ == '__main__':
    unittest.main()
