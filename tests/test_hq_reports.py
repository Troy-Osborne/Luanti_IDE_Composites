import copy
import json
import threading
import unittest
from urllib.error import HTTPError
from urllib.request import Request, urlopen
from bridge.hq_reports import ReportMirror
from bridge.capabilities import make_registry
from bridge.server import make_server

TOKEN = 'TestPublisherToken12345'
READER = 'TestReaderToken123456'


def fixture():
    p = {'x': 0, 'y': 0, 'z': 2}
    return {'schema': 'slf.hq_archive/1', 'available': True, 'headquarters': 'm3', 'retained': 1, 'complete': 1, 'failed': 0, 'cancelled': 0, 'evicted_worldwide': 0, 'reports': [{'id': 'task1', 'hq': 'm3', 'body': 'm1', 'offer': 'survey-alpha', 'status': 'complete', 'reason': 'target_reached', 'steps': 4, 'revision': 4, 'bid': 4, 'yaw': 0, 'position': p.copy(), 'goal': p.copy(), 'samples': [{'position': {'x': 0, 'y': -1, 'z': 2}, 'node': 'lab_world:ground'}]}]}


class MirrorTests(unittest.TestCase):
    def test_empty(self):
        self.assertFalse(ReportMirror().latest({})['available'])

    def test_duplicate_and_copy(self):
        m = ReportMirror(); r = fixture()
        ack = m.publish({'report': r})
        self.assertEqual(ack, m.publish({'report': copy.deepcopy(r)}))
        r['reports'][0]['reason'] = 'changed'
        self.assertEqual(m.latest({})['report']['reports'][0]['reason'], 'target_reached')
        view = m.latest({}); view['report']['reports'].clear()
        self.assertEqual(len(m.latest({})['report']['reports']), 1)
        self.assertEqual(m.publish({'report': r})['sequence'], 2)

    def test_invalid_preserves_previous(self):
        m = ReportMirror(); good = fixture(); m.publish({'report': good})
        for mutate in (lambda r: r.update(complete=2), lambda r: r['reports'][0]['goal'].update(z=3), lambda r: r['reports'][0].update(steps=True), lambda r: r['reports'][0].update(yaw=float('nan')), lambda r: r['reports'][0].update(hq='m9'), lambda r: r['reports'][0].update(status=[]), lambda r: r['reports'][0].update(samples=[{}]*6)):
            r = fixture(); mutate(r)
            with self.assertRaises(ValueError): m.publish({'report': r})
            self.assertEqual(m.latest({})['sequence'], 1)

    def test_luanti_float_counters(self):
        mirror = ReportMirror()
        row = fixture()
        ack = mirror.publish({"report": row})
        row["complete"] = row["retained"] = 1.0
        row["reports"][0].update(steps=4.0, revision=4.0, bid=4.0)
        self.assertEqual(ack, mirror.publish({"report": row}))
        for invalid in (True, 1.25, float("inf"), -1, 25):
            row["reports"][0]["bid"] = invalid
            with self.assertRaises(ValueError):
                mirror.publish({"report": row})

    def test_empty_lua_arrays(self):
        m = ReportMirror(); r = fixture(); r.update(retained=0, complete=0, reports=None)
        m.publish({'report': r}); self.assertEqual(m.latest({})['report']['reports'], [])


class HTTPTests(unittest.TestCase):
    def test_reader_scope(self):
        registry = make_registry(); ReportMirror().register(registry)
        with make_server(TOKEN, registry, 0, hq_reader_token=READER) as server:
            worker = threading.Thread(target=server.serve_forever); worker.start()
            def call(path, token, body):
                req = Request(f'http://127.0.0.1:{server.server_port}/v1/{path}', data=json.dumps(body).encode(), headers={'Authorization': 'Bearer '+token})
                try:
                    with urlopen(req, timeout=3) as res: return res.status, json.load(res)
                except HTTPError as e:
                    with e: return e.code, json.load(e)
            try:
                read = {'capability': 'fleet.report_latest', 'args': {}}
                write = {'capability': 'fleet.report_publish', 'args': {'report': fixture()}}
                self.assertEqual(call('read', READER, read)[1]['result']['available'], False)
                self.assertEqual(call('invoke', READER, write)[0], 403)
                self.assertEqual(call('capabilities', READER, {})[0], 403)
                self.assertEqual(call('read', READER, {'capability': 'core.echo'})[0], 403)
                self.assertEqual(call('read', TOKEN, write)[0], 403)
                self.assertEqual(call('invoke', TOKEN, write)[0], 200)
                self.assertEqual(call('read', READER, read)[1]['result']['report'], fixture())
                self.assertEqual(call('read', 'wrong', read)[0], 401)
            finally:
                server.shutdown(); worker.join()

    def test_token_separation(self):
        with self.assertRaises(ValueError): make_server(TOKEN, make_registry(), 0, hq_reader_token=TOKEN)
        with self.assertRaises(ValueError): make_server(TOKEN, make_registry(), 0, hq_reader_token='bad')


if __name__ == '__main__': unittest.main()
