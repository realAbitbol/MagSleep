#!/usr/bin/env python3
"""Fallback verifier for SPARKLE_EDDSA_KEY -> SUPublicEDKey on non-arm64 hosts.

The primary verifier is the Blood `magsleep.verify_key` tool; this pure-Python
Ed25519 public-key derivation keeps the signing job runnable on Intel macOS
runners where the arm64 Blood toolchain cannot execute.
"""
import base64
import hashlib
import sys

P = 2**255 - 19
D = (-121665 * pow(121666, P - 2, P)) % P
I = pow(2, (P - 1) // 4, P)


def xrecover(y: int) -> int:
    xx = (y * y - 1) * pow(D * y * y + 1, P - 2, P) % P
    x = pow(xx, (P + 3) // 8, P)
    if (x * x - xx) % P != 0:
        x = (x * I) % P
    if x % 2 != 0:
        x = P - x
    return x


BY = 4 * pow(5, P - 2, P) % P
BX = xrecover(BY)
B = (BX, BY)


def add(a, b):
    x1, y1 = a
    x2, y2 = b
    x3 = (x1 * y2 + x2 * y1) * pow(1 + D * x1 * x2 * y1 * y2, P - 2, P) % P
    y3 = (y1 * y2 + x1 * x2) * pow(1 - D * x1 * x2 * y1 * y2, P - 2, P) % P
    return x3, y3


def multiply(point, scalar):
    result = (0, 1)
    while scalar:
        if scalar & 1:
            result = add(result, point)
        point = add(point, point)
        scalar >>= 1
    return result


def public_from_seed(seed: bytes) -> bytes:
    if len(seed) != 32:
        raise ValueError("not a 32-byte Ed25519 seed")
    h = hashlib.sha512(seed).digest()
    a = int.from_bytes(h[:32], "little")
    a &= (1 << 254) - 8
    a |= 1 << 254
    x, y = multiply(B, a)
    out = bytearray(y.to_bytes(32, "little"))
    if x & 1:
        out[31] |= 0x80
    return bytes(out)


def fail(message: str) -> "NoReturn":
    print(message, file=sys.stderr)
    raise SystemExit(1)


def main() -> int:
    key = (__import__("os").environ.get("SPARKLE_EDDSA_KEY") or "").strip()
    if not key:
        fail("verify-sparkle-key: SPARKLE_EDDSA_KEY is not set")
    try:
        seed = base64.b64decode(key, validate=True)
    except Exception:
        fail("verify-sparkle-key: SPARKLE_EDDSA_KEY is not valid base64")
    if len(seed) != 32:
        fail("verify-sparkle-key: SPARKLE_EDDSA_KEY is not a 32-byte Ed25519 seed")
    path = sys.argv[1] if len(sys.argv) > 1 else "packaging/Info.plist"
    try:
        text = open(path, encoding="utf-8").read()
    except OSError:
        fail(f"verify-sparkle-key: could not read {path}")
    marker = "<key>SUPublicEDKey</key>"
    pos = text.find(marker)
    if pos < 0:
        fail(f"verify-sparkle-key: could not read SUPublicEDKey from {path}")
    start = text.find("<string>", pos)
    end = text.find("</string>", start + 8) if start >= 0 else -1
    if start < 0 or end < 0:
        fail(f"verify-sparkle-key: could not read SUPublicEDKey from {path}")
    expected = text[start + 8:end]
    derived = base64.b64encode(public_from_seed(seed)).decode()
    if derived != expected:
        fail(
            f"verify-sparkle-key: SPARKLE_EDDSA_KEY does not match SUPublicEDKey in {path}\n"
            f"  derived : {derived}\n"
            f"  expected: {expected}"
        )
    print("Sparkle EdDSA key matches the embedded SUPublicEDKey")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
