"""Read and write Chromium .pak (v5) resource packs."""
import gzip, struct, subprocess

BROTLI = b"\x1e\x9b"


class Pak:
    def __init__(self, path):
        d = open(path, "rb").read()
        self.gz = d[:2] == b"\x1f\x8b"  # locale packs are gzipped whole
        if self.gz:
            d = gzip.decompress(d)
        ver, self.enc, n, na = struct.unpack_from("<IIHH", d, 0)
        if ver != 5:
            raise ValueError(f"{path}: pak version {ver}")
        idx = [struct.unpack_from("<HI", d, 12 + 6 * i) for i in range(n + 1)]
        base = 12 + 6 * (n + 1)
        self.aliases = [struct.unpack_from("<HH", d, base + 4 * i) for i in range(na)]
        self.ids = [i for i, _ in idx[:-1]]
        self.data = {idx[i][0]: d[idx[i][1]:idx[i + 1][1]] for i in range(n)}

    def get(self, rid):
        """Return (decoded bytes, compression)."""
        raw = self.data[rid]
        if raw[:2] == BROTLI:
            return subprocess.run(["brotli", "-dc"], input=raw[8:], capture_output=True, check=True).stdout, "br"
        if raw[:2] == b"\x1f\x8b":
            return gzip.decompress(raw), "gz"
        if raw[:4] == b"\x28\xb5\x2f\xfd":
            return subprocess.run(["zstd", "-dcq"], input=raw, capture_output=True, check=True).stdout, "zst"
        return raw, ""

    def put(self, rid, body, comp=""):
        if comp == "br":
            out = subprocess.run(["brotli", "-c", "-q", "11"], input=body, capture_output=True, check=True).stdout
            body = BROTLI + len(body).to_bytes(6, "little") + out
        elif comp == "zst":
            # --stream-size keeps the content size in the header, as in stock packs
            body = subprocess.run(["zstd", "-cq", "-19", f"--stream-size={len(body)}"], input=body, capture_output=True, check=True).stdout
        elif comp == "gz":
            body = gzip.compress(body, mtime=0)
        self.data[rid] = body

    def save(self, path):
        n = len(self.ids)
        off = 12 + 6 * (n + 1) + 4 * len(self.aliases)
        head = struct.pack("<IIHH", 5, self.enc, n, len(self.aliases))
        for rid in self.ids:
            head += struct.pack("<HI", rid, off)
            off += len(self.data[rid])
        head += struct.pack("<HI", 0, off)
        head += b"".join(struct.pack("<HH", *a) for a in self.aliases)
        out = head + b"".join(self.data[i] for i in self.ids)
        with open(path, "wb") as f:
            f.write(gzip.compress(out, mtime=0) if self.gz else out)
