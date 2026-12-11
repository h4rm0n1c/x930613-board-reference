#!/usr/bin/env python3
"""Exercise event polling with an ordered fake transport, never hardware."""
import importlib.util
from pathlib import Path

spec = importlib.util.spec_from_file_location("control", Path(__file__).resolve().parents[1] /
                                             "scripts/read-platform-control.py")
control = importlib.util.module_from_spec(spec)
spec.loader.exec_module(control)

class Transport:
    def __init__(self, replenish=False):
        self.queue = [0, 2, 3]
        self.rejected = 0
        self.acks = []
        self.replenish = replenish
        self.next_sequence = 4
    def read(self, offset):
        header = {0: 0x50544143, 4: 3, 0xc: 4096, 0x1c: 0x300, 0x24: 0x400, 0x28: 16}
        if offset in header: return header[offset]
        if offset == 0x30c: return len(self.queue)
        if offset == 0x318: return self.rejected
        if offset == 0x400: return self.queue[0] if self.queue else 0
        if offset == 0x404: return 77
        if offset == 0x408: return 1
        if offset == 0x40c: return 0x100
        raise AssertionError("unexpected register read")
    def write(self, offset, token):
        assert offset == 0x314 and self.queue and token == self.queue[0]
        self.acks.append(token)
        self.queue.pop(0)
        if self.replenish:
            self.queue.append(self.next_sequence)
            self.next_sequence += 1

t = Transport()
assert [e["sequence"] for e in control.drain_events(t.read, t.write)] == [0, 2, 3]
assert t.acks == [0, 2, 3] and not t.queue
assert control.drain_events(t.read, t.write) == []
t = Transport(replenish=True)
assert len(control.drain_events(t.read, t.write)) == 8 and len(t.queue) == 3
assert len(t.acks) == 8  # sustained ingress cannot trap the caller in a loop
for limit in (0, 9, "8"):
    try: control.drain_events(t.read, t.write, limit)
    except ValueError: pass
    else: raise AssertionError("invalid drain limit accepted")

t = Transport()
def reject(offset, token): t.rejected += 1
try: control.drain_events(t.read, reject)
except RuntimeError: pass
else: raise AssertionError("rejected acknowledgement ignored")

t = Transport()
calls = 0
def torn_read(offset):
    global calls
    if offset == 0x400:
        calls += 1
        if calls == 2: return 99
    return t.read(offset)
try: control.drain_events(torn_read, t.write)
except RuntimeError: pass
else: raise AssertionError("torn head accepted")
assert not t.acks
print("PLATFORM_EVENT_HOST_PASS bounded_drain sequence_gap rejected_ack torn_head")
