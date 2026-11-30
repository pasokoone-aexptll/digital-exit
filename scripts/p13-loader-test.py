#!/usr/bin/env python3
"""一覧の実物を読まず、合成ファイルで取り込みの境界を確かめる。"""
import contextlib
import importlib.util
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

spec = importlib.util.spec_from_file_location('loader', Path(__file__).with_name('load-filter-words.py'))
loader = importlib.util.module_from_spec(spec)
spec.loader.exec_module(loader)
C = json.loads(loader.database_sql('select private.constants();'))


class LoaderTests(unittest.TestCase):
    def setUp(self):
        self.directory = tempfile.TemporaryDirectory()
        self.addCleanup(self.directory.cleanup)
        self.path = Path(self.directory.name)/'words.txt'
        self.output = io.StringIO()

    def run_load(self, value):
        self.path.write_text(value)
        calls = []
        def sql(statement, db_url=None):
            calls.append((statement, db_url))
            return json.dumps(C) if len(calls) == 1 else ''
        with patch.object(loader, 'database_sql', sql), contextlib.redirect_stdout(self.output):
            loader.load(self.path, 'service=test')
        return calls

    def test_missing(self):
        with patch.object(loader, 'database_sql') as db, contextlib.redirect_stdout(self.output):
            loader.load(self.path)
        db.assert_not_called()

    def test_comments_duplicates_and_destination(self):
        calls = self.run_load('#コメント\n\n合成語\n合成語\n')
        self.assertEqual(calls[1][1], 'service=test')
        self.assertEqual(calls[1][0].count('\\u5408'), 1)
        self.assertNotIn('合成語', self.output.getvalue())

    def test_length_max(self):
        self.run_load('文'*C['filter_word_max'])

    def test_length_over(self):
        with self.assertRaises(ValueError):
            self.run_load('文'*(C['filter_word_max']+1))

    def test_count_max(self):
        self.run_load('\n'.join('語'+str(n) for n in range(C['filter_words_max'])))

    def test_count_over(self):
        with self.assertRaises(ValueError):
            self.run_load('\n'.join('語'+str(n) for n in range(C['filter_words_max']+1)))

    def test_nul(self):
        with self.assertRaises(ValueError):
            self.run_load('a\x00b')

    def test_quote_escaping(self):
        calls = self.run_load("a'b")
        self.assertIn("a''b", calls[1][0])

    def test_real_db_rollback(self):
        original = loader.database_sql
        # 実際のDBの制約・取り込みを試し、一覧は必ずロールバック。
        self.path.write_text("p13'loader\np13'loader\n")
        def rollback(statement, db_url=None):
            if statement.startswith('begin;'):
                statement = statement.replace('insert into private.filter_words', 'delete from private.filter_words; insert into private.filter_words').replace(' commit;', ' rollback;')
            return original(statement, db_url)
        with patch.object(loader, 'database_sql', rollback), contextlib.redirect_stdout(self.output):
            loader.load(self.path)
        self.assertEqual(original("select count(*) from private.filter_words where word='p13''loader';"), '0')


if __name__ == '__main__':
    unittest.main()
