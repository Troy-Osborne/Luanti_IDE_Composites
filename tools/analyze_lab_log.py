"""Read IDE-LAB logs without changing the game or treating missing tests as passed."""
import argparse
import json
from collections import Counter
from pathlib import Path

MARKER = '[IDE-LAB] '


def analyze(lines):
    sessions = {}
    warnings = Counter()
    errors = []
    malformed = []
    for line_no, line in enumerate(lines, 1):
        if ': ERROR[' in line:
            errors.append(line_no)
        if ': WARNING[' in line:
            category = ('builtin_hash' if 'No SHA256 known for builtin file' in line
                        else 'timing' if 'took too long' in line or 'blocked for' in line
                        else 'other')
            warnings[category] += 1
        if MARKER not in line:
            continue
        try:
            event = json.loads(line.split(MARKER, 1)[1])
            if not isinstance(event, dict):
                raise ValueError('event is not an object')
            build, session, seq = (event[k] for k in ('build', 'session', 'seq'))
            # Some Lua JSON writers encode integral counters as 1.0.
            if not isinstance(build, str) or not isinstance(session, str) or (
                type(seq) not in (int, float) or seq < 1 or (type(seq) is float and not seq.is_integer())
            ):
                raise ValueError('invalid identity or sequence')
            seq = int(seq)
            if not isinstance(event.get('event'), str):
                raise ValueError('missing event type')
        except (ValueError, KeyError, TypeError):
            malformed.append(line_no)
            continue
        stage = event.get('stage', 'S00')
        if not isinstance(stage, str):
            malformed.append(line_no)
            continue
        key = (build, stage, session)
        s = sessions.setdefault(key, {'build': build, 'stage': stage, 'session': session,
            'last_seq': 0, 'sequence_issues': [], 'events': 0, 'boot': False,
            'shutdown': False, 'auto_shutdown': False, 'manual_ui_confirmed': False,
            'checks': {}, 'auto_checks': {}, 'reports': {}, 'first_line': line_no, 'last_line': line_no})
        if seq != s['last_seq'] + 1:
            s['sequence_issues'].append({'line': line_no, 'expected': s['last_seq'] + 1, 'actual': seq})
        s['last_seq'] = seq
        s['last_line'] = line_no
        s['events'] += 1
        kind = event['event']
        if kind in ('check', 'auto_check'):
            test, status = event.get('id'), event.get('status')
            if isinstance(test, str) and status in ('PASS', 'FAIL', 'PENDING', 'INCOMPLETE'):
                dest = s['auto_checks'] if kind == 'auto_check' else s['checks']
                if dest.get(test) != 'FAIL':
                    dest[test] = status
        if kind in ('boot', 'shutdown', 'auto_shutdown', 'manual_ui_confirmed'):
            s[kind] = True
        if kind in ('report', 'shutdown', 'auto_summary', 'auto_shutdown', 'auto_regression', 'checkpoint_compare', 'auto_checkpoint_compare'):
            # Retain only known diagnostic fields, not arbitrary logged text or file paths.
            s['reports'][kind] = {k: event[k] for k in ('status', 'passed', 'required', 'failed', 'missing',
                'pending', 'manual_formspec', 'session_a', 'session_b', 'ticks', 'simulated_seconds',
                'max_step_seconds', 'expected_id', 'expected_revision', 'expected_value', 'actual_id',
                'actual_revision', 'actual_value', 'ok') if k in event}
    for s in sessions.values():
        s['check_counts'] = dict(Counter(s['checks'].values()))
        s['auto_check_counts'] = dict(Counter(s['auto_checks'].values()))
        s['complete_log'] = s['boot'] and s['shutdown'] and not s['sequence_issues']
        s['error_lines_in_span'] = [n for n in errors if s['first_line'] <= n <= s['last_line']]
    return {'sessions': list(sessions.values()), 'warnings': dict(warnings), 'error_lines': errors,
            'malformed_event_lines': malformed, 'note': 'Evidence only; no cross-session gate inferred.'}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('log', type=Path)
    args = parser.parse_args()
    with args.log.open(encoding='utf-8-sig', errors='replace') as stream:
        print(json.dumps(analyze(stream), indent=2, ensure_ascii=True))


if __name__ == '__main__':
    main()
