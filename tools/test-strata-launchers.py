#!/usr/bin/env python3
"""Exercise service switching and stop failures without sudo, a GPU or real services."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
MOCK = r'''#!/usr/bin/python3
import json, os, pathlib, sys
name = pathlib.Path(sys.argv[0]).name
args = sys.argv[1:]
p = pathlib.Path(os.environ['FAKE_STATE'])
s = json.loads(p.read_text())
with pathlib.Path(os.environ['FAKE_LOG']).open('a') as f:
    f.write(name + ' ' + ' '.join(args) + '\n')
if name == 'sudo':
    if os.environ.get('DENY_SUDO'): sys.exit(1)
    if args[0] == '-n': args.pop(0)
    os.execvp(args[0], args)
if name == 'systemctl':
    scope = 'user' if '--user' in args else 'system'
    args = [a for a in args if a != '--user']
    cmd = args[0]
    unit = next((a for a in args if a.endswith('.service')), '')
    key = scope + ':' + unit
    if cmd == 'show': print(s.get(key, 'inactive'))
    elif cmd == 'is-active': sys.exit(0 if s.get(key) == 'active' else 3)
    elif cmd in ('start', 'stop'):
        s[key] = 'active' if cmd == 'start' else 'inactive'
        p.write_text(json.dumps(s))
    else: sys.exit(1)
if name == 'curl':
    url = next(a for a in args if a.startswith('http'))
    assert ':8080/' in url, url
    if s.get('user:strata-qwen4.service') == 'active': model = 'qwen4-35b-a3b-ud-iq4_xs'
    elif s.get('system:strata.service') == 'active': model = 'qwen3.8-flash-next-iq2_xs'
    else: sys.exit(7)
    if url.endswith('/v1/models'): print(json.dumps({'data': [{'id': model}]}))
    elif url.endswith('/health'): print(json.dumps({'model': model, 'loaded': True, 'max_context': int(os.getenv('HEALTH_LIMIT', '98765'))}))
    elif url.endswith('/load'): print('{"status":"loaded"}')
    else: sys.exit(1)
'''


class Launchers(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self.tmp.cleanup)
        self.dir = Path(self.tmp.name)
        # Never touch installed profiles, model weights or system services.
        for folder in ("tools", "local"):
            (self.dir / folder).mkdir()
        for src in ("tools/strata-services.sh", "tools/start-strata-qwen4.sh",
                    "tools/stop-strata.sh", "tools/strata-context.py", "local/strata-start.sh",
                    "local/strata-qwen4-iq4_xs.json", "local/strata-iq2_xs.json"):
            shutil.copyfile(ROOT / src, self.dir / src)
        iq = self.dir / "local/strata-start.sh"
        iq.write_text(iq.read_text().replace("/etc/strata/iq2-xs-performance.json",
                                             '"$ROOT/local/strata-iq2_xs.json"'))
        control = self.dir / "local/components/control"
        (control / "test/tools").mkdir(parents=True)
        (control / "active.json").write_text('{"folder":"test"}')
        self.reader = control / "test/tools/gguf_reader.py"
        self.reader.write_text("class GGUFFile:\n    def __init__(self, path):\n"
                               "        self.metadata = {'general.architecture':'toy','toy.context_length':98765}\n")
        for name in ('systemctl', 'sudo', 'curl'):
            p = self.dir / name
            p.write_text(MOCK)
            p.chmod(0o755)
        self.state = self.dir / 'state.json'
        self.log = self.dir / 'calls.log'
        self.env = dict(os.environ, PATH=str(self.dir) + ':' + os.environ['PATH'],
                        FAKE_STATE=str(self.state), FAKE_LOG=str(self.log),
                        XDG_RUNTIME_DIR=str(self.dir), STRATA_ROOT=str(self.dir))

    def run_script(self, script, states, **env):
        self.state.write_text(json.dumps(states))
        result = subprocess.run(['bash', str(self.dir / script), '--no-open'], env=self.env | env,
                                capture_output=True, text=True, timeout=15)
        return result, json.loads(self.state.read_text()), self.log.read_text() if self.log.exists() else ""

    def test_qwen_stops_iq2_before_start(self):
        r, s, log = self.run_script('tools/start-strata-qwen4.sh', {'system:strata.service': 'active'})
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(s['system:strata.service'], 'inactive')
        self.assertEqual(s['user:strata-qwen4.service'], 'active')
        self.assertLess(log.index('systemctl stop strata.service'), log.index('systemctl --user start strata-qwen4.service'))
        self.assertIn('http://127.0.0.1:8080/v1/models', log)

        profile = json.loads((self.dir / "local/strata-qwen4-iq4_xs.json").read_text())
        for key in ("args", "args_written"):
            args = profile[key]
            self.assertEqual(args[args.index("--max-context") + 1], "98765")

    def test_missing_metadata_keeps_running_model(self):
        self.reader.write_text(self.reader.read_text().replace("toy.context_length", "other.context_length"))
        initial = {"system:strata.service": "active"}
        r, state, log = self.run_script("tools/start-strata-qwen4.sh", initial)
        self.assertNotEqual(r.returncode, 0)
        self.assertEqual(initial, state)
        self.assertNotIn("systemctl", log)

    def test_wrong_context_blocks_load(self):
        r, _, log = self.run_script("tools/start-strata-qwen4.sh", {}, HEALTH_LIMIT="1")
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("max_context", r.stderr)
        self.assertNotIn("/load", log)

    def test_iq2_stops_qwen_before_start(self):
        r, s, log = self.run_script('local/strata-start.sh', {'user:strata-qwen4.service': 'active'})
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertEqual(s['user:strata-qwen4.service'], 'inactive')
        self.assertEqual(s['system:strata.service'], 'active')
        self.assertLess(log.index('systemctl --user stop strata-qwen4.service'), log.index('systemctl start strata.service'))

    def test_stop_all_and_repeat(self):
        units = ['user:strata-qwen4.service', 'system:strata.service', 'user:strata-iq2xs.service']
        for initial in ({u: 'active' for u in units}, {}):
            with self.subTest(initial=initial):
                r, s, _ = self.run_script('tools/stop-strata.sh', initial)
                self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
                self.assertTrue(all(v == 'inactive' for v in s.values()))

    def test_failed_sudo_prevents_qwen_start(self):
        r, s, log = self.run_script('tools/start-strata-qwen4.sh', {'system:strata.service': 'active'}, DENY_SUDO='1')
        self.assertNotEqual(r.returncode, 0)
        self.assertNotIn('--user start', log)
        self.assertEqual(s['system:strata.service'], 'active')

    def test_failed_stop_is_reported(self):
        r, s, _ = self.run_script('tools/stop-strata.sh',
                                 {'system:strata.service': 'active', 'user:strata-qwen4.service': 'active', 'user:strata-iq2xs.service': 'active'}, DENY_SUDO='1')
        self.assertNotEqual(r.returncode, 0)
        self.assertEqual(s['user:strata-qwen4.service'], 'inactive')
        self.assertEqual(s['user:strata-iq2xs.service'], 'inactive')
        self.assertIn('Не все службы', r.stdout)

    def test_existing_iq2_does_not_require_sudo(self):
        p = self.dir / 'local/strata-iq2_xs.json'
        profile = json.loads(p.read_text())
        args = profile["args"]
        args[args.index("--max-context") + 1] = "98765"
        p.write_text(json.dumps(profile))
        r, _, log = self.run_script('local/strata-start.sh', {'system:strata.service': 'active'}, DENY_SUDO='1')
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        self.assertNotIn('sudo ', log)


if __name__ == '__main__':
    unittest.main()
