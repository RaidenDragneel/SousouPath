#!/usr/bin/env python3
"""Offline reader for the QuestieDB "baked" format (## X- metadata in the TOC): Base64 CBOR, compressed IDs."""
import base64, struct, sys, zlib


class CBOR:
    def __init__(self, b):
        self.b, self.i = b, 0

    def byte(self):
        v = self.b[self.i]; self.i += 1; return v

    def take(self, n):
        v = self.b[self.i:self.i + n]; self.i += n; return v

    def arg(self, ai):
        if ai < 24: return ai
        if ai == 24: return self.byte()
        if ai == 25: return struct.unpack(">H", self.take(2))[0]
        if ai == 26: return struct.unpack(">I", self.take(4))[0]
        if ai == 27: return struct.unpack(">Q", self.take(8))[0]
        raise ValueError("indefinite length not supported")

    def item(self):
        ib = self.byte(); mt, ai = ib >> 5, ib & 31
        if mt == 0: return self.arg(ai)
        if mt == 1: return -1 - self.arg(ai)
        if mt == 2: return self.take(self.arg(ai))
        if mt == 3: return self.take(self.arg(ai)).decode("utf-8", "replace")
        if mt == 4: return [self.item() for _ in range(self.arg(ai))]
        if mt == 5:
            n = self.arg(ai); d = {}
            for _ in range(n):
                k = self.item(); d[k] = self.item()
            return d
        if mt == 6: self.arg(ai); return self.item()
        if mt == 7:
            if ai == 20: return False
            if ai == 21: return True
            if ai in (22, 23): return None
            if ai == 25: return struct.unpack(">e", self.take(2))[0]
            if ai == 26: return struct.unpack(">f", self.take(4))[0]
            if ai == 27: return struct.unpack(">d", self.take(8))[0]
        raise ValueError("CBOR type %d/%d" % (mt, ai))


def cbor(b):
    return CBOR(b).item()


class Baked:
    def __init__(self, toc):
        self.kv = {}
        with open(toc, encoding="utf-8") as f:
            for line in f:
                if line.startswith("## X-"):
                    k, _, v = line[3:].rstrip("\n").partition(": ")
                    self.kv[k] = v

    def stored(self, key):
        v = self.kv.get(key)
        if v is None: return None
        if v.startswith("~") and v.endswith("~") and v[1:-1].isdigit():
            return "".join(self.kv[key + "-" + str(i)] for i in range(1, int(v[1:-1]) + 1))
        return v

    def ids(self, prefix):
        raw = base64.b64decode(self.stored("X-%sIDS" % prefix))
        for wbits in (15, -15, 31):
            try:
                return cbor(zlib.decompress(raw, wbits))
            except zlib.error:
                pass
        raise ValueError("decompression failed")

    def row(self, prefix, i):
        s = self.stored("X-%s%d-S" % (prefix, i))
        return cbor(base64.b64decode(s)) if s else {}

    def field(self, prefix, i, f):
        s = self.stored("X-%s%d-%d" % (prefix, i, f))
        return cbor(base64.b64decode(s)) if s else None
