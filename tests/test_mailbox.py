import tempfile
import unittest
from pathlib import Path
from bridge.mailbox import Mailbox

class MailboxTests(unittest.TestCase):
    def test_lifecycle(self):
        with tempfile.TemporaryDirectory() as d:
            m=Mailbox(Path(d)/"box.db",["demo"])
            a=dict(id="test1",route="increment",kind="integer",value=41,destination="demo")
            self.assertFalse(m.submit(a)["duplicate"])
            self.assertTrue(m.submit(a)["duplicate"])
            self.assertEqual(m.next({})["object"]["value"],41)
            self.assertEqual(m.inspect(dict(id="test1",destination="demo"))["state"],"queued")
            with self.assertRaises(ValueError): m.submit(dict(a,value=2))
            self.assertEqual(m.complete(dict(id="test1",status="ok",value=42))["state"],"ready")
            self.assertTrue(m.complete(dict(id="test1",status="ok",value=42))["duplicate"])
            self.assertEqual(m.collect(dict(destination="demo"))["object"]["value"],42)
            self.assertEqual(m.inspect(dict(id="test1",destination="demo"))["value"],42)
            m.db.close()
            m=Mailbox(Path(d)/"box.db",["demo"])
            self.assertEqual(m.collect(dict(destination="demo"))["object"]["id"],"test1")
            self.assertEqual(m.ack(dict(destination="demo",id="test1"))["state"],"acked")
            self.assertFalse(m.collect(dict(destination="demo"))["available"])
            self.assertEqual(m.inspect(dict(id="test1",destination="demo"))["state"],"acked")
            self.assertFalse(m.inspect(dict(id="missing",destination="demo"))["available"])
            self.assertTrue(m.submit(a)["duplicate"])
            with self.assertRaises(ValueError): m.submit(dict(a,id="x",destination="ungranted"))
            with self.assertRaises(ValueError): m.submit(dict(a,id="x",value=True))
            m.db.close()

if __name__=="__main__": unittest.main()
