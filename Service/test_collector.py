import io
import json
import os
import sqlite3
import tempfile
import unittest
from unittest.mock import patch
from collector import application


class TestCollector(unittest.TestCase):
    def test_schema_and_counters(self):
        def send(**fields):
            body = json.dumps(dict({"version": 1, "family": "other", "categories": ["cache", "logs"]}, **fields)).encode()
            env = {"PATH_INFO": "/v1/cleanup", "REQUEST_METHOD": "POST", "CONTENT_LENGTH": str(len(body)),
                   "CONTENT_TYPE": "application/json", "wsgi.input": io.BytesIO(body)}
            status = []
            application(env, lambda code, headers: status.append(code))
            return status[0].split()[0]

        with tempfile.TemporaryDirectory() as tmp, patch.dict(os.environ, JSPACE_COUNTER_DB=tmp + "/db"):
            for bad in [dict(path="private"), dict(version=True), dict(categories=["logs", "logs"]),
                        dict(family="com.personal.App"), dict(categories=["/Users/test"]), dict(categories=[{}])]:
                self.assertEqual(send(**bad), "400")
            self.assertEqual(send(), "204")
            self.assertEqual(send(categories=["cache"]), "204")
            db = sqlite3.connect(tmp + "/db")
            self.assertEqual(db.execute("SELECT * FROM totals ORDER BY category").fetchall(),
                             [("other", "cache", 2), ("other", "logs", 1)])
            db.close()
