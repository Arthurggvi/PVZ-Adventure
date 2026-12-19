#!/usr/bin/env python3
"""Godot 4.7.2 remote profiler collector; Python standard library only.

Wire/source references, pinned to 4.7.2-stable:
  core/debugger/remote_debugger_peer.cpp: uint32 LE length + encoded Variant
  core/debugger/remote_debugger.cpp: [message, thread_id, data] envelopes
  core/io/marshalls.cpp: Variant binary serialization
  servers/debugger/servers_debugger.cpp: servers/visual profiler schemas
  servers/rendering/rendering_server_default.cpp: visual values are timestamps

Run listener FIRST. Launch Godot with --remote-debug tcp://127.0.0.1:6007.
Do not combine with --debug or --profiling. The latter starts the LOCAL scripts
profiler, whereas remote profiling uses the servers profiler.

Example:
  python godot_remote_profiler.py --out capture.jsonl --raw capture.bin \
      --summary capture.summary.json --start-on diagnosis:ready \
      --stop-on diagnosis:end --visual

Fixture: emit diagnosis:ready, yield, wait for is_profiling("servers"), then
emit diagnosis:begin and later diagnosis:end. The --start-on command goes to
the message's thread. In-flight GDScript functions at the initial enable may
have invalid timings; discard warm-up frames and reset while already enabled.
All packets are retained; marker selection is based on receive ORDER only.
Use marker payload frame numbers/ticks to refine exact frame boundaries.
"""

import argparse
import base64
from collections import Counter, defaultdict
import json
import math
import os
from pathlib import Path
import socket
import struct
import sys
import time


MAX_PACKET = 8 << 20


class DecodeError(ValueError):
    pass


class VariantReader:
    def __init__(self, data):
        self.data = memoryview(data)
        self.pos = 0

    def take(self, size):
        if size < 0 or self.pos + size > len(self.data):
            raise DecodeError("Truncated Variant at byte %d (need %d)" % (self.pos, size))
        result = self.data[self.pos:self.pos + size]
        self.pos += size
        return result

    def unpack(self, fmt):
        return struct.unpack("<" + fmt, self.take(struct.calcsize("<" + fmt)))[0]

    def string(self):
        size = self.unpack("I")
        value = bytes(self.take(size)).decode("utf-8")
        self.take((-size) % 4)
        return value.rstrip("\0")

    def container_type(self, kind):
        if kind == 1:
            self.unpack("I")
        elif kind in (2, 3):
            self.string()

    def read(self, depth=0):
        if depth > 64:
            raise DecodeError("Variant nesting exceeds 64")
        header = self.unpack("I")
        kind = header & 0xFF
        wide = bool(header & (1 << 16))
        if kind == 0:
            return None
        if kind == 1:
            return bool(self.unpack("I"))
        if kind == 2:
            return self.unpack("q" if wide else "i")
        if kind == 3:
            return self.unpack("d" if wide else "f")
        if kind in (4, 21):
            return self.string()
        if kind in (27, 28):
            self.container_type((header >> 16) & 3)
            if kind == 27:
                self.container_type((header >> 18) & 3)
            count = self.unpack("I") & 0x7FFFFFFF
            minimum = 8 if kind == 27 else 4
            if count > (len(self.data) - self.pos) // minimum:
                raise DecodeError("Impossible container length")
            if kind == 28:
                return [self.read(depth + 1) for _ in range(count)]
            pairs = [[self.read(depth + 1), self.read(depth + 1)] for _ in range(count)]
            if all(isinstance(k, str) for k, _ in pairs):
                return dict(pairs)
            return {"variant_dictionary_pairs": pairs}
        if kind == 29:
            count = self.unpack("I")
            value = bytes(self.take(count))
            self.take((-count) % 4)
            return {"packed_byte_array_base64": base64.b64encode(value).decode("ascii")}
        if kind in (30, 31, 32, 33):
            count = self.unpack("I")
            fmt = {30: "i", 31: "q", 32: "f", 33: "d"}[kind]
            size = struct.calcsize("<" + fmt)
            raw = self.take(count * size)
            return list(struct.unpack("<%d%s" % (count, fmt), raw))
        if kind == 34:
            count = self.unpack("I")
            if count > (len(self.data) - self.pos) // 4:
                raise DecodeError("Impossible packed string length")
            return [self.string() for _ in range(count)]
        if kind in (23, 24):
            if kind == 24 and not wide:
                raise DecodeError("Full object serialization is unsupported")
            return {"rid" if kind == 23 else "object_id": self.unpack("Q")}
        float_components = {5: 2, 7: 4, 9: 3, 11: 6, 12: 4, 14: 4,
                            15: 4, 16: 6, 17: 9, 18: 12, 19: 16, 20: 4}
        int_components = {6: 2, 8: 4, 10: 3, 13: 4}
        if kind in float_components or kind in int_components:
            count = (int_components if kind in int_components else float_components)[kind]
            fmt = "i" if kind in int_components else ("d" if wide and kind != 20 else "f")
            values = [self.unpack(fmt) for _ in range(count)]
            return {"variant_type": kind, "values": values}
        if kind in (35, 36, 37, 38):
            count = self.unpack("I")
            width = {35: 2, 36: 3, 37: 4, 38: 4}[kind]
            fmt = "d" if wide and kind != 37 else "f"
            size = struct.calcsize("<" + fmt)
            raw = self.take(count * width * size)
            values = struct.unpack("<%d%s" % (count * width, fmt), raw)
            return {"variant_type": kind,
                    "values": [values[i:i + width] for i in range(0, len(values), width)]}
        raise DecodeError("Unsupported Variant type %d header 0x%x at byte %d" %
                          (kind, header, self.pos - 4))


def decode_variant(payload):
    reader = VariantReader(payload)
    value = reader.read()
    if reader.pos != len(payload):
        raise DecodeError("Trailing bytes: %d" % (len(payload) - reader.pos))
    return value


def encode_variant(value):
    """Only simple data needed for profiler controls; never serialize objects."""
    if value is None:
        return struct.pack("<I", 0)
    if isinstance(value, bool):
        return struct.pack("<II", 1, int(value))
    if isinstance(value, int):
        return (struct.pack("<Ii", 2, value) if -(1 << 31) <= value < (1 << 31)
                else struct.pack("<Iq", 2 | (1 << 16), value))
    if isinstance(value, float):
        return struct.pack("<Id", 3 | (1 << 16), value)
    if isinstance(value, str):
        data = value.encode("utf-8")
        return struct.pack("<II", 4, len(data)) + data + b"\0" * ((-len(data)) % 4)
    if isinstance(value, (list, tuple)):
        return struct.pack("<II", 28, len(value)) + b"".join(encode_variant(v) for v in value)
    raise TypeError("Cannot encode %s" % type(value).__name__)


def send_message(connection, message, thread_id, data):
    payload = encode_variant([message, thread_id, data])
    if len(payload) > MAX_PACKET - 4:
        raise ValueError("Control packet exceeds Godot limit")
    connection.sendall(struct.pack("<I", len(payload)) + payload)


def parse_servers(data, signatures):
    if len(data) < 8:
        raise DecodeError("Servers profiler payload too short")
    parsed = dict(zip(("frame_number", "frame_time_s", "process_time_s", "physics_time_s",
                       "physics_frame_time_s", "script_time_s"), data[:6]))
    server_count = data[6]
    if not isinstance(server_count, int) or server_count < 0:
        raise DecodeError("Invalid server count")
    position = 7
    servers = []
    for _ in range(server_count):
        if position + 2 > len(data):
            raise DecodeError("Missing server header")
        name, slots = data[position:position + 2]
        position += 2
        if not isinstance(slots, int) or slots < 0 or slots % 2 or position + slots > len(data):
            raise DecodeError("Invalid server function slots")
        servers.append({"name": name, "functions": [
            {"name": data[j], "time_s": data[j + 1]}
            for j in range(position, position + slots, 2)]})
        position += slots
    if position >= len(data):
        raise DecodeError("Missing script function count")
    slots = data[position]
    position += 1
    if not isinstance(slots, int) or slots < 0 or slots % 5 or position + slots != len(data):
        raise DecodeError("Invalid script function slots")
    functions = []
    for i in range(position, position + slots, 5):
        sig_id, calls, self_s, total_s, internal_s = data[i:i + 5]
        functions.append({"signature_id": sig_id, "signature": signatures.get(sig_id),
                          "calls": calls, "self_s": self_s, "total_s": total_s,
                          "internal_s": internal_s})
    parsed.update(servers=servers, functions=functions)
    return parsed


def parse_visual(data):
    if len(data) < 2 or not isinstance(data[1], int) or data[1] < 0 or data[1] % 3:
        raise DecodeError("Invalid visual profiler header")
    if len(data) != 2 + data[1]:
        raise DecodeError("Visual profiler size mismatch")
    return {"frame_number": data[0], "areas": [
        {"name": data[i], "cpu_timestamp_ms": data[i + 1], "gpu_timestamp_ms": data[i + 2]}
        for i in range(2, len(data), 3)],
        "units_note": "Cumulative frame-relative timestamps, not area durations"}


def clean_json(value):
    if isinstance(value, float) and not math.isfinite(value):
        return str(value)
    if isinstance(value, dict):
        return {str(k): clean_json(v) for k, v in value.items()}
    if isinstance(value, (list, tuple)):
        return [clean_json(v) for v in value]
    return value


def marker_frame(data):
    """Accept [frame, ticks, ...] or [{"frame": frame, ...}]."""
    if not data:
        return None
    item = data[0]
    if isinstance(item, int) and not isinstance(item, bool):
        return item
    if isinstance(item, dict):
        for key in ("frame", "frame_number", "process_frame", "process_frames"):
            if isinstance(item.get(key), int) and not isinstance(item[key], bool):
                return item[key]
    return None


def summarize_frames(path, begin_frame, end_frame, args):
    """Second streaming pass permits exact frame filtering even if packets lag."""
    functions = defaultdict(lambda: {"calls": 0, "self_s": 0.0, "total_s": 0.0, "internal_s": 0.0})
    server_functions = defaultdict(float)
    sums = Counter()
    seen = set()
    visual_seen = set()
    frame_span = []
    boundary_mode = begin_frame is not None and end_frame is not None
    with path.open(encoding="utf-8") as log:
        for line in log:
            event = json.loads(line)
            name = event.get("message")
            if name not in ("servers:profile_frame", "visual:profile_frame") or "parsed" not in event:
                continue
            parsed = event["parsed"]
            frame = parsed["frame_number"]
            if boundary_mode:
                lower = frame >= begin_frame if args.begin_inclusive else frame > begin_frame
                upper = frame <= end_frame if args.end_inclusive else frame < end_frame
                keep = lower and upper
            else:
                keep = event.get("selected", False)
            if not keep:
                continue
            if name == "visual:profile_frame":
                visual_seen.add(frame)
                continue
            if frame in seen:
                continue
            seen.add(frame)
            frame_span.append(frame)
            for key in ("frame_time_s", "process_time_s", "physics_time_s", "script_time_s"):
                sums[key] += parsed[key]
            for server in parsed["servers"]:
                for function in server["functions"]:
                    server_functions[(server["name"], function["name"])] += function["time_s"]
            for row in parsed["functions"]:
                signature = row["signature"] or "unresolved:%s" % row["signature_id"]
                for key in ("calls", "self_s", "total_s", "internal_s"):
                    functions[signature][key] += row[key]
    return {
        "frame_selection": ("explicit marker frame numbers" if boundary_mode else "receive-order markers"),
        "begin_marker_frame": begin_frame, "end_marker_frame": end_frame,
        "begin_inclusive": args.begin_inclusive, "end_inclusive": args.end_inclusive,
        "selected_unique_frames": len(seen), "selected_visual_frames": len(visual_seen),
        "first_selected_frame": min(frame_span) if frame_span else None,
        "last_selected_frame": max(frame_span) if frame_span else None,
        "sum_reported_frame_fields": dict(sums),
        "functions_from_selected_frames": sorted(
            [dict(signature=signature, **values) for signature, values in functions.items()],
            key=lambda row: row["self_s"], reverse=True),
        "server_functions_from_selected_frames": sorted(
            [{"server": server, "function": name, "time_s": seconds}
             for (server, name), seconds in server_functions.items()],
            key=lambda row: row["time_s"], reverse=True),
    }


def collect(args):
    out = Path(args.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    raw_path = Path(args.raw or str(out) + ".bin")
    summary_path = Path(args.summary or str(out) + ".summary.json")
    status_path = Path(args.status or str(out) + ".status.json")
    raw_path.parent.mkdir(parents=True, exist_ok=True)
    summary_path.parent.mkdir(parents=True, exist_ok=True)
    status_path.parent.mkdir(parents=True, exist_ok=True)
    def status(state, **extra):
        temporary = status_path.with_name(status_path.name + ".tmp")
        temporary.write_text(json.dumps(dict(state=state, pid=os.getpid(), port=args.port,
                                             output=str(out), **extra)) + "\n", encoding="utf-8")
        temporary.replace(status_path)
    signatures = {}
    counts = Counter()
    functions = defaultdict(lambda: {"calls": 0, "self_s": 0.0, "total_s": 0.0, "internal_s": 0.0})
    sums = Counter()
    totals = []
    markers = []
    sequence = 0
    selected = args.begin_message is None
    began = False
    ended = False
    started = False
    stopped = False
    errors = []
    first_frame = None
    last_frame = None
    seen_frames = set()
    start_clock = time.monotonic()
    begin_frame = None
    end_frame = None

    with out.open("w", encoding="utf-8", buffering=1) as log, raw_path.open("wb") as raw:
        def emit(event):
            nonlocal sequence
            sequence += 1
            event.update(sequence=sequence, receive_elapsed_s=time.monotonic() - start_clock)
            log.write(json.dumps(clean_json(event), ensure_ascii=False, separators=(",", ":")) + "\n")

        def command(conn, name, thread_id, data):
            send_message(conn, name, thread_id, data)
            emit({"direction": "out", "message": name, "thread_id": thread_id, "data": data})

        with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as listener:
            listener.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
            listener.bind(("127.0.0.1", args.port))
            listener.listen(1)
            listener.settimeout(args.accept_timeout)
            status("listening")
            print("LISTENING 127.0.0.1:%d %s" % (args.port, out), flush=True)
            try:
                conn, address = listener.accept()
            except socket.timeout:
                errors.append("Timed out waiting for Godot connection")
                conn = None
            if conn is not None:
                with conn:
                    conn.settimeout(0.5)
                    conn.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
                    emit({"event": "connected", "peer": address})
                    status("connected", peer=address)
                    buffer = bytearray()
                    consumed_bytes = 0
                    last_data = time.monotonic()
                    connection_start = last_data
                    try:
                        while True:
                            now = time.monotonic()
                            if now - connection_start > args.max_seconds:
                                errors.append("Reached maximum capture duration")
                                break
                            if now - last_data > args.idle_timeout:
                                errors.append("Timed out waiting for debugger traffic")
                                break
                            try:
                                chunk = conn.recv(262144)
                            except socket.timeout:
                                continue
                            if not chunk:
                                if buffer:
                                    errors.append("Connection closed with a partial packet (%d bytes)" % len(buffer))
                                break
                            last_data = time.monotonic()
                            # Preserve every received byte even if framing or decoding fails.
                            raw.write(chunk)
                            buffer.extend(chunk)
                            while len(buffer) >= 4:
                                size = struct.unpack_from("<I", buffer)[0]
                                if size > MAX_PACKET or size < 4:
                                    raise DecodeError("Invalid wire packet size %d" % size)
                                if len(buffer) < 4 + size:
                                    break
                                framed = bytes(buffer[:4 + size])
                                del buffer[:4 + size]
                                raw_offset = consumed_bytes
                                consumed_bytes += len(framed)
                                try:
                                    envelope = decode_variant(framed[4:])
                                    if (not isinstance(envelope, list) or len(envelope) != 3
                                            or not isinstance(envelope[0], str)
                                            or not isinstance(envelope[1], int)
                                            or not isinstance(envelope[2], list)):
                                        raise DecodeError("Unexpected debugger envelope")
                                    name, thread_id, data = envelope
                                    counts[name] += 1
                                    event = {"direction": "in", "message": name, "thread_id": thread_id,
                                             "data": data, "raw_offset": raw_offset, "packet_bytes": size}
                                    if name == args.begin_message:
                                        selected = True
                                        began = True
                                        begin_frame = marker_frame(data)
                                        markers.append({"message": name, "data": data, "sequence": sequence + 1})
                                    if name == args.end_message:
                                        selected = False
                                        ended = True
                                        end_frame = marker_frame(data)
                                        markers.append({"message": name, "data": data, "sequence": sequence + 1})
                                    event["selected"] = selected
                                    if name == "servers:function_signature":
                                        if len(data) != 2:
                                            raise DecodeError("Invalid function signature packet")
                                        signatures[int(data[1])] = data[0]
                                    elif name in ("servers:profile_frame", "servers:profile_total"):
                                        parsed = parse_servers(data, signatures)
                                        event["parsed"] = parsed
                                        if name.endswith("profile_total"):
                                            totals.append(parsed)
                                        elif selected:
                                            frame_number = parsed["frame_number"]
                                            if frame_number in seen_frames:
                                                event["duplicate_frame_number"] = True
                                            else:
                                                seen_frames.add(frame_number)
                                                first_frame = frame_number if first_frame is None else min(first_frame, frame_number)
                                                last_frame = frame_number if last_frame is None else max(last_frame, frame_number)
                                                for key in ("frame_time_s", "process_time_s", "physics_time_s", "script_time_s"):
                                                    sums[key] += parsed[key]
                                                for row in parsed["functions"]:
                                                    signature = row["signature"] or "unresolved:%s" % row["signature_id"]
                                                    for key in ("calls", "self_s", "total_s", "internal_s"):
                                                        functions[signature][key] += row[key]
                                    elif name == "visual:profile_frame":
                                        event["parsed"] = parse_visual(data)
                                    emit(event)
                                    if name == args.start_on and not started:
                                        command(conn, "profiler:servers", thread_id, [True, [args.max_functions, args.native]])
                                        if args.visual:
                                            command(conn, "profiler:visual", thread_id, [True, []])
                                        started = True
                                        print("PROFILERS ENABLE REQUEST SENT", flush=True)
                                    if name == args.stop_on and not stopped:
                                        command(conn, "profiler:servers", thread_id, [False, []])
                                        if args.visual:
                                            command(conn, "profiler:visual", thread_id, [False, []])
                                        stopped = True
                                except (DecodeError, UnicodeError, ValueError, TypeError, IndexError, struct.error) as exc:
                                    message = "%s: %s" % (type(exc).__name__, exc)
                                    errors.append(message)
                                    emit({"event": "decode_error", "error": message, "raw_offset": raw_offset,
                                          "packet_bytes": size})
                    except (KeyboardInterrupt, OSError, DecodeError) as exc:
                        errors.append("%s: %s" % (type(exc).__name__, exc))
                    emit({"event": "disconnected"})
    frame_summary = summarize_frames(out, begin_frame, end_frame, args)
    summary = {
        "message_counts": dict(counts), "errors": errors, "markers": markers,
        "begin_seen": began, "end_seen": ended, "enable_request_sent": started,
        "disable_request_sent": stopped, **frame_summary,
        "profile_total_packets": totals,
        "notes": [
            "Function/server/frame times are seconds; visual CPU/GPU values are timestamp offsets in milliseconds.",
            "Selected frames follow receive-order markers; exact boundaries require fixture-provided frame numbers/ticks.",
            "Function sums reflect transmitted top-N rows; they are not complete if max-functions is exceeded.",
            "Inclusive function totals overlap and must not be added as independent costs.",
            "These are instrumented elapsed times, not OS thread CPU accounting or a full native call-chain profile.",
            "Godot 4.7.2 clears native_calls every frame; use profile_frame aggregates for native calls, not profile_total.",
            "Visual markers can be nested; do not sum raw timestamps or assume adjacent differences are exclusive totals."
        ], "jsonl_path": str(out), "raw_path": str(raw_path)
    }
    summary_path.write_text(json.dumps(clean_json(summary), ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    status("failed" if errors else "completed", packets=sum(counts.values()),
           selected_frames=frame_summary["selected_unique_frames"], errors=errors,
           summary=str(summary_path))
    print("DONE packets=%d selected_frames=%d errors=%d summary=%s" %
          (sum(counts.values()), frame_summary["selected_unique_frames"], len(errors), summary_path), flush=True)
    return 1 if errors else 0


def self_test():
    # Independent golden bytes, including 32/64 bit numbers, padding and typed arrays.
    assert decode_variant(bytes.fromhex("02000000feffffff")) == -2
    assert decode_variant(bytes.fromhex("020001000000000001000000")) == 4294967296
    assert decode_variant(bytes.fromhex("030000000000c03f")) == 1.5
    assert decode_variant(bytes.fromhex("040000000300000061626300")) == "abc"
    assert decode_variant(bytes.fromhex("1c000100020000000200000002000000070000000200000009000000")) == [7, 9]
    expected_control = bytes.fromhex(
        "1c00000003000000040000001000000070726f66696c65723a73657276657273"
        "020000002a0000001c0000000200000001000000010000001c00000002000000"
        "02000000001000000100000001000000")
    command = ["profiler:servers", 42, [True, [4096, True]]]
    encoded = encode_variant(command)
    assert encoded == expected_control
    assert decode_variant(encoded) == command
    assert encoded[:8] == bytes.fromhex("1c00000003000000")
    parsed = parse_servers([12, .02, .018, .003, 1 / 60, .004, 1,
                            "physics_2d", 2, "step", .002, 5,
                            0, 7, .001, .004, .002], {0: "res://a.gd::5::work"})
    assert parsed["functions"][0]["calls"] == 7
    assert parsed["functions"][0]["self_s"] == .001
    assert parsed["servers"][0]["functions"][0]["time_s"] == .002
    visual = parse_visual([12, 6, "begin", 0.0, 0.0, "end", 2.0, 3.0])
    assert visual["areas"][1]["gpu_timestamp_ms"] == 3.0
    try:
        decode_variant(bytes.fromhex("04000000090000006162"))
    except DecodeError:
        pass
    else:
        raise AssertionError("Truncated string was not rejected")
    print("SELF_TEST_OK")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--out", default="godot-profiler.jsonl")
    parser.add_argument("--raw")
    parser.add_argument("--summary")
    parser.add_argument("--status", help="Atomic readiness/status JSON; default <out>.status.json")
    parser.add_argument("--port", type=int, default=6007)
    parser.add_argument("--accept-timeout", type=float, default=90)
    parser.add_argument("--idle-timeout", type=float, default=60)
    parser.add_argument("--max-seconds", type=float, default=180)
    parser.add_argument("--start-on", help="Message that triggers servers enable, e.g. diagnosis:ready")
    parser.add_argument("--stop-on", help="Message that triggers servers disable, e.g. diagnosis:end")
    parser.add_argument("--begin-message", default="diagnosis:begin")
    parser.add_argument("--end-message", default="diagnosis:end")
    parser.add_argument("--begin-inclusive", action="store_true", help="Include the begin marker's frame")
    parser.add_argument("--end-inclusive", action="store_true", help="Include the end marker's frame")
    parser.add_argument("--max-functions", type=int, default=4096)
    parser.add_argument("--native", action=argparse.BooleanOptionalAction, default=True)
    parser.add_argument("--visual", action="store_true")
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        self_test()
        return 0
    if not 1 <= args.port <= 65535 or args.max_functions < 1:
        parser.error("Invalid port or max-functions")
    return collect(args)


if __name__ == "__main__":
    sys.exit(main())
