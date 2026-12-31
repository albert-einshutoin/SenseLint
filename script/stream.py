"""One outstanding JSON Lines request per process. macOS pipes, no buffered readline."""
from contextlib import contextmanager
import json
import os
import select
import subprocess
import time

TIMEOUT = 5
MAX_BYTES = 1 << 20


def decode_reply(line):
    def unique(pairs):
        obj = {}
        for key, value in pairs:
            if key in obj:
                raise ValueError("duplicate reply key")
            obj[key] = value
        return obj

    return json.loads(line, object_pairs_hook=unique)


@contextmanager
def session(executable):
    with subprocess.Popen([executable], stdin=subprocess.PIPE, stdout=subprocess.PIPE, bufsize=0) as child:
        try:
            os.set_blocking(child.stdin.fileno(), False)
            os.set_blocking(child.stdout.fileno(), False)
            yield child
            child.stdin.close()
            if child.wait(timeout=TIMEOUT):
                raise ValueError("CLI exit failure")
            if child.stdout.read(1) != b"":
                raise ValueError("unexpected output or open pipe after last reply")
        finally:
            if child.poll() is None:
                child.kill()
            child.wait()


def exchange(child, request, *, final=False, deadline=None):
    end = time.monotonic() + TIMEOUT
    if deadline is not None:
        end = min(end, deadline)

    def ready(readers, writers):
        left = end - time.monotonic()
        if left > 0:
            reads, writes, _ = select.select(readers, writers, [], left)
            if reads or writes:
                return
        raise TimeoutError("JSON Lines request or reply timed out")

    pending = memoryview(request)
    while pending:
        ready([], [child.stdin])
        written = child.stdin.write(pending)
        if written:
            pending = pending[written:]
    if final:
        child.stdin.close()

    reply = bytearray()
    while True:
        ready([child.stdout], [])
        chunk = child.stdout.read(min(65536, MAX_BYTES + 1 - len(reply)))
        if chunk is None:
            continue
        if not chunk:
            raise ValueError("EOF before reply delimiter")
        reply.extend(chunk)
        if b"\n" in chunk:
            if chunk.index(b"\n") != len(chunk) - 1:
                raise ValueError("unexpected bytes after reply delimiter")
            reply.pop()
            return reply
        if len(reply) > MAX_BYTES:
            raise ValueError("reply exceeds 1 MiB")
