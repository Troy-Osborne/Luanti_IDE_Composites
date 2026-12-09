import json
import unittest
from tools.analyze_lab_log import analyze


def line(seq, kind, session='a', **fields):
    return '[IDE-LAB] ' + json.dumps(dict(build='S01-002', stage='S01', session=session,
        seq=seq, event=kind, **fields))


class LogTests(unittest.TestCase):
    def test_separate_sessions_and_human(self):
        r = analyze([line(1, 'boot'), line(1, 'boot', 'b'), line(2, 'auto_check', id='x', status='PASS'),
            line(2, 'manual_ui_confirmed', 'b'), line(3, 'shutdown'), line(3, 'shutdown', 'b')])
        a, b = r['sessions']
        self.assertTrue(a['complete_log'] and b['complete_log'])
        self.assertFalse(a['manual_ui_confirmed'])
        self.assertTrue(b['manual_ui_confirmed'])
        self.assertEqual(a['auto_checks'], {'x': 'PASS'})
        self.assertEqual(b['auto_checks'], {})

    def test_failure_sticky_and_missing_sequence(self):
        s = analyze([line(1, 'boot'), line(3, 'auto_check', id='x', status='FAIL'),
            line(4, 'auto_check', id='x', status='PASS'), line(5, 'shutdown')])['sessions'][0]
        self.assertEqual(s['auto_checks']['x'], 'FAIL')
        self.assertFalse(s['complete_log'])
        self.assertEqual(s['sequence_issues'][0]['expected'], 2)

    def test_malformed_and_pending(self):
        r = analyze(['old: WARNING[Main]: No SHA256 known for builtin file x', '[IDE-LAB] {',
            line(1, 'boot'), line(2, 'auto_check', id='x', status='PENDING'),
            'now: ERROR[Server]: error'])
        self.assertEqual(r['warnings'], {'builtin_hash': 1})
        self.assertEqual(r['malformed_event_lines'], [2])
        self.assertEqual(r['error_lines'], [5])
        self.assertFalse(r['sessions'][0]['complete_log'])
        self.assertEqual(r['sessions'][0]['auto_checks']['x'], 'PENDING')

    def test_lua_json_integral_sequence_numbers(self):
        r = analyze([line(1.0, 'boot'), line(2.0, 'shutdown'), line(3.5, 'unrecognized')])
        self.assertTrue(r['sessions'][0]['complete_log'])
        self.assertEqual(r['malformed_event_lines'], [3])

    def test_shutdown_does_not_claim_ui(self):
        s = analyze([line(1, 'boot'), line(2, 'auto_shutdown', status='PASS'),
                     line(3, 'shutdown')])['sessions'][0]
        self.assertFalse(s['manual_ui_confirmed'])
        self.assertTrue(s['auto_shutdown'])


if __name__ == '__main__':
    unittest.main()
