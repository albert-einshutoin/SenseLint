"""Drive both callers with real pipes. Helpers also exit on their own if a deadline regresses."""
from contextlib import contextmanager
import json
import signal
import subprocess
import sys
import unittest
from unittest.mock import patch

import bench
import verify
from script import stream


@contextmanager
def peer(program):
    popen = subprocess.Popen
    children = []

    def launch(args, **kwargs):
        code = "import sys,time\nwrite=sys.stdout.buffer.write\nflush=sys.stdout.flush\n" + program
        child = popen([sys.executable, "-I", "-S", "-c", code], **kwargs)
        children.append(child)
        return child

    with patch("script.stream.subprocess.Popen", launch):
        yield children


class StreamTests(unittest.TestCase):
    def test_partial_or_trickled_reply_does_not_extend_deadline(self):
        for run, output in [(verify.verify, "write(b'{');flush();time.sleep(2)"),
                            (bench.bench, "for _ in range(40): write(b' ');flush();time.sleep(.05)")]:
            with self.subTest(run=run.__name__), peer("sys.stdin.readline()\n" + output) as children:
                with patch.object(stream, "TIMEOUT", .4), self.assertRaises(TimeoutError):
                    run("synthetic")
                self.assertEqual(children[0].returncode, -signal.SIGKILL)

    def test_duplicate_last_correct_value_rejected_in_each_caller(self):
        output = json.loads((verify.base / "cases.json").read_text())[0]["output"]
        program = f"""
import json
q = json.loads(sys.stdin.readline())
q.pop('input')
q['expectedRevision'] = q.pop('revision')
q['output'] = {output!r}
line = json.dumps(q).replace('"status":', r'"\\u0073tatus":"wrong","status":')
print(line, flush=True)
"""
        for run in (verify.verify, bench.bench):
            with self.subTest(run=run.__name__), peer(program) as children:
                with self.assertRaisesRegex(ValueError, "duplicate reply key"):
                    run("synthetic")
                self.assertIsNotNone(children[0].returncode)
        for bad in (b'{"error":0,"error":1}', b'{"a":[{"x":1,"x":1}]}'):
            with self.assertRaisesRegex(ValueError, "duplicate reply key"):
                stream.decode_reply(bad)

    def test_frame_bound_and_eof(self):
        with peer("write(b' '*1048576);flush();write(b'\\n');flush()"), stream.session("test") as child:
            self.assertEqual(len(stream.exchange(child, b"x\n")), stream.MAX_BYTES)
        for program, reason in [("write(b'x'*1048577);flush();time.sleep(2)", "1 MiB"),
                                ("write(b'{}');flush()", "EOF"),
                                ("write(b'{}\\n{}\\n');flush()", "unexpected")]:
            with self.subTest(reason=reason), peer("sys.stdin.readline()\n"+program) as children:
                with self.assertRaisesRegex(ValueError, reason), stream.session("test") as child:
                    stream.exchange(child, b"x\n")
                self.assertIsNotNone(children[0].returncode)

    def test_unread_request_and_failed_exit(self):
        with peer("time.sleep(2)") as children, patch.object(stream, "TIMEOUT", .4):
            with self.assertRaises(TimeoutError), stream.session("test") as child:
                stream.exchange(child, b"x" * (stream.MAX_BYTES + 1))
            self.assertEqual(children[0].returncode, -signal.SIGKILL)
        with peer("sys.stdin.readline();print('{}',flush=True);sys.exit(3)") as children:
            with self.assertRaisesRegex(ValueError, "exit failure"), stream.session("test") as child:
                stream.exchange(child, b"x\n")
            self.assertEqual(children[0].returncode, 3)
