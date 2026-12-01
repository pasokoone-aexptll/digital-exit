#!/usr/bin/env python3
"""P-22: ローカル DB のトランザクションで検証し、すべて rollback する。"""
import importlib.util
from pathlib import Path
import sys
import unittest
import uuid

sys.path.insert(0, str(Path(__file__).parent/'prod'))
import common


def load(name, filename):
    spec = importlib.util.spec_from_file_location(name, Path(__file__).parent/'prod'/filename)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


owner = load('owner', 'make-owner.py')
build = load('build_device', 'build-device.py')


class OwnerTests(unittest.TestCase):
    def scenario(self, consent=True, other=False, repeat=False, outdated=False):
        person, second = uuid.uuid4(), uuid.uuid4()
        email = f'p22-{person.hex}@example.test'
        sql = owner.statement(email).removeprefix('begin;').removesuffix('commit;\n')
        fixture = f"""begin;
set local log_statement='none'; set local log_min_error_statement='panic';
lock table private.members in exclusive mode;
truncate private.members cascade;
insert into auth.users(id,email) values('{person}',{common.literal(email)});
insert into private.policy(singleton,version,terms_url,privacy_url) values(true,'p22','https://example.test/terms','https://example.test/privacy')
on conflict(singleton) do update set version='p22';
"""
        if consent:
            version = 'old' if outdated else 'p22'
            fixture += f"insert into private.consents(id,age_band,guardian_declared,policy_version) values('{person}','18_plus',false,'{version}');"
        if other:
            fixture += f"insert into auth.users(id,email) values('{second}','p22-other-{second.hex}@example.test'); insert into private.members(id) values('{second}');"
        if repeat:
            sql += 'drop table pg_temp.owner_result;\n' + owner.statement(email).removeprefix('begin;').removesuffix('commit;\n')
        result = common.sql(fixture + sql + f"select 'member='||operator::text||','||review::text from private.members where id='{person}'; rollback;")
        return result.splitlines()

    def test_consented(self):
        result = self.scenario()
        self.assertIn('created', result)
        self.assertIn('member=true,false', result)

    def test_no_consent(self):
        result = self.scenario(consent=False)
        self.assertIn('consent_required', result)
        self.assertFalse(any(x.startswith('member=') for x in result))

    def test_other_member(self):
        result = self.scenario(other=True)
        self.assertIn('members_exist', result)
        self.assertFalse(any(x.startswith('member=') for x in result))

    def test_second_run(self):
        result = self.scenario(repeat=True)
        self.assertEqual(result.count('created'), 1)
        self.assertEqual(result.count('already_done'), 1)
        self.assertIn('member=true,false', result)

    def test_old_consent(self):
        self.assertIn('consent_required', self.scenario(outdated=True))

    def test_unsafe_input(self):
        for email in ('', 'a\nb', 'a$owner$b', 'a\x00b'):
            with self.assertRaises(ValueError):
                owner.statement(email)

    def test_device_selection(self):
        def device(kind, transport, state):
            return {'hardwareProperties': {'deviceType': kind},
                    'connectionProperties': {'transportType': transport, 'tunnelState': state}}
        available = [device('iPhone', 'localNetwork', 'disconnected'), device('iPhone', 'wired', 'connected')]
        unavailable = [device('iPhone', 'sameMachine', 'disconnected'), device('iPhone', None, 'unavailable'),
                       device('iPad', 'wired', 'connected')]
        self.assertEqual(build.connected_iphones(available + unavailable), available)

    def test_device_config(self):
        value = build.configuration('a'*20, 'A'*10, 'sb_publishable_synthetic')
        self.assertIn('https:/$()/', value)
        self.assertNotIn('Local.xcconfig', value)
        self.assertIn('sh.dreamcloud.exit', value)
        self.assertIn('Automatic', value)
        for team, key in [('x', 'sb_publishable_synthetic'), ('A'*10, 'sb_secret_synthetic')]:
            with self.assertRaises(ValueError):
                build.configuration('a'*20, team, key)


if __name__ == '__main__':
    unittest.main()
