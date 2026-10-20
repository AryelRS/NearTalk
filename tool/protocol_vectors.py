#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Generates the NearTalk protocol v1 test vectors (docs/protocol/v1.md §15).

An independent reference for the wire format: the Dart code (F1.2/F1.6) must
reproduce every valid vector byte for byte and reject every invalid one.

    python3 -I tool/protocol_vectors.py     # needs the `cryptography` package

Before writing anything it checks its own Noise implementation against the
official vectors in test/fixtures/protocol/v1/noise_reference.json (input,
never rewritten). Output is deterministic: rerunning must not change the
fixtures. All keys here are test-only (ADR-0006 B-04).
"""
import base64
import hashlib
import hmac
import ipaddress
import json
import math
import pathlib
import struct

from cryptography.exceptions import InvalidTag
from cryptography.hazmat.primitives.asymmetric.x25519 import X25519PrivateKey, X25519PublicKey
from cryptography.hazmat.primitives.ciphers.aead import ChaCha20Poly1305
from cryptography.hazmat.primitives.serialization import Encoding, PublicFormat

OUT = pathlib.Path(__file__).resolve().parent.parent / 'test/fixtures/protocol/v1'
VERSION = 1
MAX_COUNTER = 1 << 48
KIND = {'HS_PAIR_1': 0x01, 'HS_PAIR_2': 0x02, 'HS_SESSION_1': 0x03, 'HS_SESSION_2': 0x04,
        'CONTROL': 0x10, 'MEDIA': 0x20}


def hx(b: bytes) -> str:
    return b.hex()


def u8(v): return bytes([v])
def u16(v): return struct.pack('>H', v)
def u32(v): return struct.pack('>I', v)
def u64(v): return struct.pack('>Q', v)


def sha256(b: bytes) -> bytes:
    return hashlib.sha256(b).digest()


def hkdf(salt: bytes, ikm: bytes, info: bytes, length: int) -> bytes:
    """RFC 5869; an empty salt is HashLen zero bytes."""
    prk = hmac.new(salt or bytes(32), ikm, hashlib.sha256).digest()
    out, block = b'', b''
    for i in range(1, math.ceil(length / 32) + 1):
        block = hmac.new(prk, block + info + bytes([i]), hashlib.sha256).digest()
        out += block
    return out[:length]


def noise_nonce(counter: int) -> bytes:
    return b'\0\0\0\0' + struct.pack('<Q', counter)


def aead_seal(key: bytes, counter: int, ad: bytes, plaintext: bytes) -> bytes:
    return ChaCha20Poly1305(key).encrypt(noise_nonce(counter), plaintext, ad)


def aead_open(key: bytes, counter: int, ad: bytes, ciphertext: bytes) -> bytes:
    return ChaCha20Poly1305(key).decrypt(noise_nonce(counter), ciphertext, ad)


# ---- Noise rev. 34 (only what NearTalk uses: KK and IKpsk1) ---------------------

def x25519_pub(priv: bytes) -> bytes:
    return X25519PrivateKey.from_private_bytes(priv).public_key().public_bytes(Encoding.Raw, PublicFormat.Raw)


def x25519(priv: bytes, pub: bytes) -> bytes:
    return X25519PrivateKey.from_private_bytes(priv).exchange(X25519PublicKey.from_public_bytes(pub))


def noise_hkdf(ck: bytes, ikm: bytes, n: int):
    temp = hmac.new(ck, ikm, hashlib.sha256).digest()
    outs, prev = [], b''
    for i in range(1, n + 1):
        prev = hmac.new(temp, prev + bytes([i]), hashlib.sha256).digest()
        outs.append(prev)
    return outs


PATTERNS = {
    'KK': {'pre': ['s', 's'], 'msgs': [['e', 'es', 'ss'], ['e', 'ee', 'se']]},
    'IKpsk1': {'pre': [None, 's'], 'msgs': [['e', 'es', 's', 'ss', 'psk'], ['e', 'ee', 'se']]},
}


class Handshake:
    def __init__(self, pattern, initiator, prologue, s, e, rs=None, psk=None):
        name = f'Noise_{pattern}_25519_ChaChaPoly_SHA256'.encode()
        self.h = name.ljust(32, b'\0') if len(name) <= 32 else sha256(name)
        self.ck, self.k, self.n = self.h, None, 0
        self.pattern, self.initiator, self.s, self.e, self.rs, self.psk = pattern, initiator, s, e, rs, psk
        self.re = None
        self.has_psk = 'psk' in pattern
        self.mix_hash(prologue)
        pre_i, pre_r = PATTERNS[pattern]['pre']
        if pre_i:
            self.mix_hash(x25519_pub(s) if initiator else rs)
        if pre_r:
            self.mix_hash(rs if initiator else x25519_pub(s))

    def mix_hash(self, data):
        self.h = sha256(self.h + data)

    def mix_key(self, ikm):
        self.ck, self.k = noise_hkdf(self.ck, ikm, 2)
        self.n = 0

    def mix_key_and_hash(self, ikm):
        self.ck, temp_h, self.k = noise_hkdf(self.ck, ikm, 3)
        self.mix_hash(temp_h)
        self.n = 0

    def encrypt_and_hash(self, pt):
        ct = pt if self.k is None else aead_seal(self.k, self.n, self.h, pt)
        if self.k is not None:
            self.n += 1
        self.mix_hash(ct)
        return ct

    def decrypt_and_hash(self, ct):
        pt = ct if self.k is None else aead_open(self.k, self.n, self.h, ct)
        if self.k is not None:
            self.n += 1
        self.mix_hash(ct)
        return pt

    def dh_token(self, token):
        ours, theirs = token[0], token[1]
        if not self.initiator:
            ours, theirs = theirs, ours
        mine = self.e if ours == 'e' else self.s
        other = self.re if theirs == 'e' else self.rs
        self.mix_key(x25519(mine, other))

    def write(self, index, payload=b''):
        out = b''
        for t in PATTERNS[self.pattern]['msgs'][index]:
            if t == 'e':
                pub = x25519_pub(self.e)
                out += pub
                self.mix_hash(pub)
                if self.has_psk:
                    self.mix_key(pub)
            elif t == 's':
                out += self.encrypt_and_hash(x25519_pub(self.s))
            elif t == 'psk':
                self.mix_key_and_hash(self.psk)
            else:
                self.dh_token(t)
        return out + self.encrypt_and_hash(payload)

    def read(self, index, msg):
        for t in PATTERNS[self.pattern]['msgs'][index]:
            if t == 'e':
                self.re, msg = msg[:32], msg[32:]
                self.mix_hash(self.re)
                if self.has_psk:
                    self.mix_key(self.re)
            elif t == 's':
                n = 48 if self.k is not None else 32
                self.rs, msg = self.decrypt_and_hash(msg[:n]), msg[n:]
            elif t == 'psk':
                self.mix_key_and_hash(self.psk)
            else:
                self.dh_token(t)
        return self.decrypt_and_hash(msg)

    def split(self):
        return noise_hkdf(self.ck, b'', 2)


def run_handshake(pattern, prologue, si, sr, ei, er, psk=None, payloads=(b'', b'')):
    rs_for_i = x25519_pub(sr)
    rs_for_r = x25519_pub(si) if PATTERNS[pattern]['pre'][0] else None
    i = Handshake(pattern, True, prologue, si, ei, rs=rs_for_i, psk=psk)
    r = Handshake(pattern, False, prologue, sr, er, rs=rs_for_r, psk=psk)
    m1 = i.write(0, payloads[0])
    assert r.read(0, m1) == payloads[0]
    m2 = r.write(1, payloads[1])
    assert i.read(1, m2) == payloads[1]
    assert i.h == r.h and i.split() == r.split()
    return m1, m2, i.h, i.split()


def rejected_message_1(pattern, prologue_i, prologue_r, si, sr, rs_for_r, psk_i=None, psk_r=None):
    """A message 1 the responder must reject: it closes without replying."""
    m1 = Handshake(pattern, True, prologue_i, si, test_key(0x61), rs=x25519_pub(sr), psk=psk_i).write(0)
    try:
        Handshake(pattern, False, prologue_r, sr, test_key(0x62), rs=rs_for_r, psk=psk_r).read(0, m1)
    except InvalidTag:
        return m1
    raise AssertionError(f'{pattern} message 1 was accepted')


def check_noise_reference():
    ref = json.loads((OUT / 'noise_reference.json').read_text())
    for v in ref['vectors']:
        pattern = v['protocol_name'].split('_')[1]
        b = bytes.fromhex
        psk = b(v['init_psks'][0]) if v.get('init_psks') else None
        msgs = v['messages']
        m1, m2, h, (k1, k2) = run_handshake(
            pattern, b(v['init_prologue']), b(v['init_static']), b(v['resp_static']),
            b(v['init_ephemeral']), b(v['resp_ephemeral']), psk,
            (b(msgs[0]['payload']), b(msgs[1]['payload'])))
        assert hx(m1) == msgs[0]['ciphertext'] and hx(m2) == msgs[1]['ciphertext'], pattern
        assert hx(h) == v['handshake_hash'], pattern
        for idx, m in enumerate(msgs[2:]):
            key = k1 if idx % 2 == 0 else k2
            assert hx(aead_seal(key, idx // 2, b'', b(m['payload']))) == m['ciphertext'], pattern


# ---- Shared test identities --------------------------------------------------

def test_key(byte: int) -> bytes:
    return bytes([byte]) * 32


DEVICE_ID = bytes(range(16))
INVITER_STATIC = test_key(0x11)
INVITEE_STATIC = test_key(0x22)
PSK = test_key(0x5c)
H32 = test_key(0xc3)
SID = 0x0A1B2C3D
CONTROL_KEY = test_key(0x0f)


def sas(h: bytes) -> dict:
    raw = hkdf(b'', h, b'NearTalk SAS v1', 8)
    digits = f'{int.from_bytes(raw, "big") % 10**15:015d}'
    return {'h': hx(h), 'sas_bytes': hx(raw), 'digits': digits,
            'display': ' '.join(digits[i:i + 3] for i in range(0, 15, 3))}


def derive(h: bytes, k_i2r: bytes, k_r2i: bytes) -> dict:
    return {'k_control_i2r': hx(hkdf(h, k_i2r, b'NearTalk v1 control', 32)),
            'k_control_r2i': hx(hkdf(h, k_r2i, b'NearTalk v1 control', 32)),
            'k_media_i2r': hx(hkdf(h, k_i2r, b'NearTalk v1 media', 32))}


# ---- QR payload (§4.2) ---------------------------------------------------------

def qr_payload(s_pub, expires_in=120, port=47110, addrs=('192.168.3.7',), version=VERSION, psk=PSK,
               device_id=DEVICE_ID):
    return (b'NTP' + u8(version) + device_id + s_pub + psk + u16(expires_in) + u16(port) + u8(len(addrs))
            + b''.join(ipaddress.IPv4Address(a).packed for a in addrs))


def qr_text(payload: bytes) -> str:
    return 'neartalk:' + base64.urlsafe_b64encode(payload).rstrip(b'=').decode()


def non_canonical(text: str) -> str:
    """Same payload, different last character (non-zero leftover bits)."""
    body = text[9:]
    want = base64.urlsafe_b64decode(body + '=' * (-len(body) % 4))
    alphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_'
    for c in alphabet:
        cand = body[:-1] + c
        if cand != body and base64.urlsafe_b64decode(cand + '=' * (-len(cand) % 4)) == want:
            return 'neartalk:' + cand
    raise AssertionError('no non-canonical variant')


def qr_vectors():
    s_pub = x25519_pub(INVITER_STATIC)
    good = qr_payload(s_pub, addrs=('192.168.3.7', '10.220.167.134'))

    def text(**kw):
        return qr_text(qr_payload(kw.pop('s_pub', s_pub), **kw))

    valid = [
        {'note': 'typical', 'payload': hx(good), 'text': qr_text(good),
         'fields': {'device_id': hx(DEVICE_ID), 's_pub': hx(s_pub), 'psk': hx(PSK), 'expires_in': 120,
                    'port': 47110, 'addrs': ['192.168.3.7', '10.220.167.134']}},
        {'note': 'bounds: 30 s, port 65535, 172.16/12 edges and link-local',
         'text': text(expires_in=30, port=65535, addrs=('172.16.0.1', '172.31.255.254', '169.254.1.1'))},
        {'note': 'bounds: 300 s, port 1, four addresses',
         'text': text(expires_in=300, port=1, addrs=('10.0.0.1', '10.0.0.2', '192.168.0.1', '192.168.255.254'))},
    ]
    bad = lambda reason, t: {'reason': reason, 'text': t}
    invalid = [
        bad('prefix', 'neartalx:' + qr_text(good)[9:]),
        bad('padding', qr_text(good) + '='),
        bad('character outside base64url', qr_text(good)[:-1] + '+'),
        bad('non-canonical base64url', non_canonical(qr_text(good))),
        bad('version 2 (show "update NearTalk")', text(version=2)),
        bad('truncated', qr_text(good[:-1])),
        bad('trailing byte', qr_text(good + b'\0')),
        bad('no address', text(addrs=())),
        bad('five addresses', text(addrs=('10.0.0.1',) * 5)),
        bad('expires_in 29', text(expires_in=29)),
        bad('expires_in 301', text(expires_in=301)),
        bad('port 0', text(port=0)),
        bad('low-order s_pub u=0', text(s_pub=bytes(32))),
        bad('low-order s_pub u=1', text(s_pub=b'\x01' + bytes(31))),
    ] + [bad(f'address {a}', text(addrs=(a,))) for a in (
        '8.8.8.8', '127.0.0.1', '0.0.0.0', '172.15.255.255', '172.32.0.1', '192.169.0.1',
        '169.255.0.1', '100.64.0.1', '224.0.0.1')]
    return {'valid': valid, 'invalid': invalid}


def prologue_session() -> bytes:
    return b'NearTalk' + u8(VERSION) + u8(0x02)


def prologue_pairing(payload: bytes) -> bytes:
    return b'NearTalk' + u8(VERSION) + u8(0x01) + sha256(payload)


def prologue_vectors():
    payload = qr_payload(x25519_pub(INVITER_STATIC), addrs=('192.168.3.7', '10.220.167.134'))
    return {
        'pairing': {'qr_payload': hx(payload), 'prologue': hx(prologue_pairing(payload))},
        'session': {'prologue': hx(prologue_session())},
        'protocol_names': {'pairing': 'Noise_IKpsk1_25519_ChaChaPoly_SHA256',
                           'session': 'Noise_KK_25519_ChaChaPoly_SHA256'},
    }


# ---- Frames ------------------------------------------------------------------

def control_frame(key: bytes, counter: int, plaintext: bytes) -> bytes:
    assert 0 <= counter < MAX_COUNTER
    header = u8(VERSION) + u8(KIND['CONTROL']) + u64(counter)
    return header + aead_seal(key, counter, header, plaintext)


def media_datagram(key, rx_index, counter, session_id, frame_seq, opus) -> bytes:
    header = u8(VERSION) + u8(KIND['MEDIA']) + u32(rx_index) + u64(counter)
    return header + aead_seal(key, counter, header, u32(session_id) + u32(frame_seq) + opus)


def tcp(frame: bytes) -> bytes:
    return u16(len(frame)) + frame


def name(s: bytes) -> bytes:
    return u8(len(s)) + s


STATUS_AVAILABLE = u8(0x01) + u8(0)


def handshake_vectors():
    # Session: Noise_KK between two paired contacts.
    a, b = test_key(0x31), test_key(0x32)
    ea, eb = test_key(0x41), test_key(0x42)
    m1, m2, h, (k1, k2) = run_handshake('KK', prologue_session(), a, b, ea, eb)
    keys = derive(h, k1, k2)
    session = {
        'initiator_static': hx(a), 'responder_static': hx(b),
        'initiator_ephemeral': hx(ea), 'responder_ephemeral': hx(eb),
        'prologue': hx(prologue_session()),
        'hs_session_1_tcp': hx(tcp(u8(VERSION) + u8(KIND['HS_SESSION_1']) + m1)),
        'hs_session_2_tcp': hx(tcp(u8(VERSION) + u8(KIND['HS_SESSION_2']) + m2)),
        'handshake_hash': hx(h), 'k_i2r': hx(k1), 'k_r2i': hx(k2), **keys,
        'first_status_tcp': hx(tcp(control_frame(bytes.fromhex(keys['k_control_r2i']), 0, STATUS_AVAILABLE))),
    }
    # Pairing: Noise_IKpsk1, invitee (scanner) initiates with the QR's psk.
    payload = qr_payload(x25519_pub(INVITER_STATIC))
    ei, er = test_key(0x51), test_key(0x52)
    p1, p2, ph, (q1, q2) = run_handshake('IKpsk1', prologue_pairing(payload), INVITEE_STATIC, INVITER_STATIC,
                                         ei, er, psk=PSK)
    pkeys = derive(ph, q1, q2)
    del pkeys['k_media_i2r']  # pairing channels carry control only
    hello = u8(0x20) + bytes(range(16, 32)) + name('Ana María'.encode())
    pairing = {
        'invitee_static': hx(INVITEE_STATIC), 'inviter_static': hx(INVITER_STATIC),
        'invitee_ephemeral': hx(ei), 'inviter_ephemeral': hx(er), 'psk': hx(PSK),
        'qr_payload': hx(payload), 'prologue': hx(prologue_pairing(payload)),
        'hs_pair_1_tcp': hx(tcp(u8(VERSION) + u8(KIND['HS_PAIR_1']) + p1)),
        'hs_pair_2_tcp': hx(tcp(u8(VERSION) + u8(KIND['HS_PAIR_2']) + p2)),
        'handshake_hash': hx(ph), 'k_i2r': hx(q1), 'k_r2i': hx(q2), **pkeys, 'sas': sas(ph),
        'first_pair_hello_tcp': hx(tcp(control_frame(bytes.fromhex(pkeys['k_control_i2r']), 0, hello))),
    }
    assert len(p1) + 2 == 98 and len(p2) + 2 == 50 and len(m1) + 2 == 50 and len(m2) + 2 == 50
    # Message 1 that must be rejected, against the responders above.
    wrong_psk = test_key(0x5d)
    guessed = qr_payload(x25519_pub(INVITER_STATIC), psk=wrong_psk)
    bad_pair = rejected_message_1('IKpsk1', prologue_pairing(guessed), prologue_pairing(payload), INVITEE_STATIC,
                                  INVITER_STATIC, None, psk_i=wrong_psk, psk_r=PSK)
    stranger = test_key(0x33)
    bad_session = rejected_message_1('KK', prologue_session(), prologue_session(), stranger, b, x25519_pub(a))
    rejected = [
        {'note': 'HS_PAIR_1 built with a wrong psk (and its QR): pairing_ikpsk1\'s inviter closes without replying '
                 'and counts it only in the IP budget (§4.3)', 'psk': hx(wrong_psk),
         'hs_pair_1_tcp': hx(tcp(u8(VERSION) + u8(KIND['HS_PAIR_1']) + bad_pair))},
        {'note': 'HS_SESSION_1 from a stranger: no contact of session_kk\'s responder matches, so it closes without '
                 'replying 250 ± 50 ms later (§7.2)', 'stranger_static': hx(stranger),
         'hs_session_1_tcp': hx(tcp(u8(VERSION) + u8(KIND['HS_SESSION_1']) + bad_session))},
    ]
    return {'session_kk': session, 'pairing_ikpsk1': pairing, 'rejected_message_1': rejected}


def key_vectors():
    k_i2r, k_r2i, h = bytes.fromhex('11' * 16 + '22' * 16), test_key(0x33), test_key(0xa5)
    padded = next(sas(sha256(bytes([i]))) for i in range(256) if sas(sha256(bytes([i])))['digits'][0] == '0')
    return {'derive': [{'k_i2r': hx(k_i2r), 'k_r2i': hx(k_r2i), 'h': hx(h), **derive(h, k_i2r, k_r2i)}],
            'sas': [sas(h), padded]}


# ---- Control messages (§9) -----------------------------------------------------

FORBIDDEN = {0x061C, 0x2028, 0x2029, 0x2060, 0xFEFF, *range(0x200B, 0x2010), *range(0x202A, 0x202F),
             *range(0x2066, 0x206A)}


def name_ok(raw: bytes) -> bool:
    """Reference check for the `name` type (§2)."""
    try:
        s = raw.decode('utf-8')  # rejects overlongs and surrogates
    except UnicodeDecodeError:
        return False
    return (len(raw) <= 64 and len(s) <= 32
            and not any(ord(c) < 0x20 or 0x7F <= ord(c) <= 0x9F or ord(c) in FORBIDDEN for c in s))


def control_vectors():
    hello = lambda n: u8(0x20) + DEVICE_ID + name(n)
    valid = [
        ('STATUS available', u8(0x01) + u8(0)),
        ('STATUS do_not_disturb', u8(0x01) + u8(1)),
        ('STATUS unavailable', u8(0x01) + u8(2)),
        ('TX_REQUEST 20 ms, 24 kb/s, FEC', u8(0x02) + u32(SID) + u8(1) + u8(20) + u8(24) + u8(1)),
        ('TX_REQUEST bounds 10 ms, 6 kb/s', u8(0x02) + u32(SID) + u8(1) + u8(10) + u8(6) + u8(0)),
        ('TX_REQUEST bounds 40 ms, 64 kb/s', u8(0x02) + u32(SID) + u8(1) + u8(40) + u8(64) + u8(0)),
        ('TX_REQUEST reserved flag bits are ignored (FEC on)',
         u8(0x02) + u32(SID) + u8(1) + u8(20) + u8(24) + u8(0xFF)),
        ('TX_ACCEPT', u8(0x03) + u32(SID) + u32(0x00C0FFEE) + u16(47111)),
        ('TX_ACCEPT media_port 65535', u8(0x03) + u32(SID) + u32(1) + u16(65535)),
        ('TX_REJECT', u8(0x04) + u32(SID)),
        ('TX_END released, 150 frames', u8(0x05) + u32(SID) + u32(150) + u8(0)),
        ('TX_END cancelled, no frames', u8(0x05) + u32(SID) + u32(0) + u8(2)),
        ('TX_STOP', u8(0x06) + u32(SID)),
        ('UNPAIR', u8(0x07)),
        ('CLOSE idle', u8(0x08) + u8(0)),
        ('CLOSE pairing done', u8(0x08) + u8(3)),
        ('ERROR unexpected_message about TX_REQUEST', u8(0x09) + u8(3) + u8(0x02)),
        ('ERROR malformed about an empty plaintext', u8(0x09) + u8(1) + u8(0)),
        ('RX_REPORT', u8(0x87) + u32(SID) + u16(85)),
        ('RX_REPORT loss 1000', u8(0x87) + u32(SID) + u16(1000)),
        ('BUZZ', u8(0x88)),
        ('STATUS_ACK', u8(0x8A)),
        ('PAIR_HELLO', hello('Ana María'.encode())),
        ('PAIR_HELLO empty name', hello(b'')),
        ('PAIR_HELLO 32 code points in 64 bytes', hello('ñ'.encode() * 32)),
        ('PAIR_CONFIRM', u8(0x21) + H32),
        ('PAIR_COMMIT', u8(0x22) + H32),
        ('PAIR_COMMIT_ACK', u8(0x23) + H32),
        ('PAIR_ABORT', u8(0x24)),
    ]
    invalid = [
        ('empty plaintext', b'', 'malformed'),
        ('msg_type 0x00', u8(0x00), 'unsupported_message'),
        ('unknown type 0x30', u8(0x30) + b'\x01', 'unsupported_message'),
        ('STATUS without body', u8(0x01), 'malformed'),
        ('STATUS state 3', u8(0x01) + u8(3), 'malformed'),
        ('STATUS trailing byte', u8(0x01) + u8(0) + u8(0), 'malformed'),
        ('TX_REQUEST codec 0', u8(0x02) + u32(SID) + u8(0) + u8(20) + u8(24) + u8(1), 'malformed'),
        ('TX_REQUEST codec 2', u8(0x02) + u32(SID) + u8(2) + u8(20) + u8(24) + u8(1), 'malformed'),
        ('TX_REQUEST frame_ms 30', u8(0x02) + u32(SID) + u8(1) + u8(30) + u8(24) + u8(1), 'malformed'),
        ('TX_REQUEST bitrate 5', u8(0x02) + u32(SID) + u8(1) + u8(20) + u8(5) + u8(1), 'malformed'),
        ('TX_REQUEST bitrate 65', u8(0x02) + u32(SID) + u8(1) + u8(20) + u8(65) + u8(1), 'malformed'),
        ('TX_ACCEPT media_port 0', u8(0x03) + u32(SID) + u32(1) + u16(0), 'malformed'),
        ('TX_REJECT truncated', u8(0x04) + u32(SID)[:3], 'malformed'),
        ('TX_END reason 4', u8(0x05) + u32(SID) + u32(0) + u8(4), 'malformed'),
        ('UNPAIR with a body', u8(0x07) + u8(0), 'malformed'),
        ('CLOSE reason 4', u8(0x08) + u8(4), 'malformed'),
        ('ERROR code 0', u8(0x09) + u8(0) + u8(2), 'malformed'),
        ('ERROR code 6', u8(0x09) + u8(6) + u8(2), 'malformed'),
        ('RX_REPORT loss 1001', u8(0x87) + u32(SID) + u16(1001), 'malformed'),
        ('BUZZ with a body', u8(0x88) + u8(0), 'malformed'),
        ('STATUS_ACK with a body', u8(0x8A) + u8(0), 'malformed'),
        ('PAIR_HELLO 65 bytes', hello('ñ'.encode() * 32 + b'a'), 'malformed'),
        ('PAIR_HELLO 33 code points', hello(b'a' * 33), 'malformed'),
        ('PAIR_HELLO length beyond body', u8(0x20) + DEVICE_ID + u8(5) + b'abc', 'malformed'),
        ('PAIR_HELLO overlong NUL (C0 80)', hello(b'a\xc0\x80'), 'malformed'),
        ('PAIR_HELLO surrogate (ED A0 80)', hello(b'a\xed\xa0\x80'), 'malformed'),
        ('PAIR_HELLO invalid UTF-8', hello(b'\xff\xfe'), 'malformed'),
        ('PAIR_HELLO NUL', hello(b'a\x00b'), 'malformed'),
        ('PAIR_HELLO C0 control BEL', hello(b'a\x07b'), 'malformed'),
        ('PAIR_HELLO C1 control NEL', hello('a\u0085b'.encode()), 'malformed'),
        ('PAIR_HELLO right-to-left override', hello('a‮b'.encode()), 'malformed'),
        ('PAIR_HELLO zero-width space', hello('a​b'.encode()), 'malformed'),
        ('PAIR_HELLO byte order mark', hello('﻿a'.encode()), 'malformed'),
        ('PAIR_HELLO line separator', hello('a b'.encode()), 'malformed'),
        ('PAIR_CONFIRM short h', u8(0x21) + H32[:31], 'malformed'),
        ('PAIR_ABORT with a body', u8(0x24) + u8(0), 'malformed'),
    ]
    # The `name` cases above must agree with the reference check.
    for note, p in valid:
        if p[:1] == b'\x20':
            assert name_ok(p[18:]), note
    for note, p, _ in invalid:
        if p[:1] == b'\x20' and len(p) > 17 and p[17] == len(p) - 18:
            assert not name_ok(p[18:]), note
    return {
        'valid': [{'note': n, 'plaintext': hx(p)} for n, p in valid],
        'ignorable': [{'note': 'unknown type with the high bit set: drop and continue',
                       'plaintext': hx(u8(0x90) + bytes(200))},
                      {'note': 'reserved VERSIONS (0x89): v1 ignores it', 'plaintext': hx(u8(0x89) + b'\x01\x01')}],
        'invalid': [{'note': n, 'plaintext': hx(p), 'error': e} for n, p, e in invalid],
    }


# ---- Frames and datagrams (§6) -------------------------------------------------

def opus_cbr(size: int, toc: int = 0x48) -> bytes:
    """A stand-in Opus packet of `size` bytes: TOC 0x48 = SILK WB 20 ms, mono, one frame (code 0)."""
    return u8(toc) + bytes((i * 37 + 11) % 251 for i in range(size - 1))


def opus_cbr_padded(size: int) -> bytes:
    """Code 3 packet with one frame and Opus padding up to `size` (RFC 6716 §3.2.5)."""
    pad = 10
    return u8(0x4B) + u8(0x41) + u8(pad) + bytes((i * 29 + 3) % 251 for i in range(size - 3 - pad)) + bytes(pad)


def replay_sequence():
    events = [(0, True), (1, True), (2, True), (200, True), (72, True), (73, True), (199, True), (200, True),
              (201, False), (201, True), (MAX_COUNTER - 1, True), (MAX_COUNTER - 128, True),
              (MAX_COUNTER - 129, True)]
    top, seen, out = None, set(), []
    for c, authentic in events:
        in_window = top is None or c > top or (top - 127 <= c <= top and c not in seen)
        accept = in_window and authentic
        if accept:
            seen.add(c)
            top = c if top is None else max(top, c)
        out.append({'counter': c, 'authentic': authentic, 'expected': 'accept' if accept else 'reject'})
    return out


def frame_vectors():
    s = math.ceil(24 * 20 / 8)  # S for 24 kb/s and 20 ms = 60 bytes
    c0 = control_frame(CONTROL_KEY, 0, STATUS_AVAILABLE)
    tx_end = u8(0x05) + u32(SID) + u32(150) + u8(0)
    c1 = control_frame(CONTROL_KEY, 1, tx_end)
    m = media_datagram(CONTROL_KEY, 0x00C0FFEE, 42, SID, 7, opus_cbr(s))
    mp = media_datagram(CONTROL_KEY, 0x00C0FFEE, 43, SID, 8, opus_cbr_padded(s))
    biggest = media_datagram(CONTROL_KEY, 1, 0, SID, 0, opus_cbr(320))
    assert len(biggest) == 358
    tag = bytearray(c0)
    tag[-1] ^= 1
    hdr = bytearray(m)
    hdr[5] ^= 1  # rx_index is in the AD

    def media_bad(reason, opus, counts=True, **kw):
        args = dict(rx_index=0x00C0FFEE, counter=50, session_id=SID, frame_seq=9)
        args.update(kw)
        return {'reason': reason, 'counts_as_violation': counts,
                'datagram': hx(media_datagram(CONTROL_KEY, opus=opus, **args))}

    def unauthenticated(reason, datagram):
        return {'reason': reason, 'counts_as_violation': False, 'datagram': hx(datagram)}

    return {
        'key': hx(CONTROL_KEY),
        'note': 'The same key is used for CONTROL and MEDIA here only to keep the vectors short.',
        'control': [
            {'counter': 0, 'plaintext': hx(STATUS_AVAILABLE), 'frame': hx(c0), 'tcp_bytes': hx(tcp(c0))},
            {'counter': 1, 'plaintext': hx(tx_end), 'frame': hx(c1), 'tcp_bytes': hx(tcp(c1))},
            {'note': 'two frames back to back in one TCP read', 'tcp_bytes': hx(tcp(c0) + tcp(c1))},
        ],
        'media': {
            'negotiated': {'session_id': SID, 'rx_index': 0x00C0FFEE, 'frame_ms': 20, 'bitrate_kbps': 24, 'S': s},
            'note': 'Each invalid datagram is checked on its own, from the state left by the two code 0/3 valid ones. '
                    'Only those that pass the AEAD count toward the 50-violation rule (§6.3).',
            'opus_note': 'The opus bytes are stand-ins with a valid TOC and the right length, not decodable audio.',
            'opus_decodable': False,
            'valid': [
                {'note': 'code 0', 'counter': 42, 'frame_seq': 7, 'opus': hx(opus_cbr(s)), 'datagram': hx(m)},
                {'note': 'code 3, one frame, Opus padding', 'counter': 43, 'frame_seq': 8,
                 'opus': hx(opus_cbr_padded(s)), 'datagram': hx(mp)},
                {'note': 'largest datagram: 64 kb/s, 40 ms, S = 320', 'datagram': hx(biggest)},
            ],
            'invalid': [
                media_bad('opus shorter than S (not constant size)', opus_cbr(s - 1)),
                media_bad('opus longer than S', opus_cbr(s + 1)),
                media_bad('stereo TOC', opus_cbr(s, toc=0x4C)),
                media_bad('two frames (code 1)', opus_cbr(s, toc=0x49)),
                media_bad('40 ms packet in a 20 ms transmission', opus_cbr(s, toc=0x50)),
                media_bad('session_id of another transmission', opus_cbr(s), session_id=SID + 1),
                media_bad('frame_seq more than 100 past the last accepted (8)', opus_cbr(s), frame_seq=8 + 101),
                unauthenticated('header altered (AD)', bytes(hdr)),
                unauthenticated('counter 2^48', u8(VERSION) + u8(KIND['MEDIA']) + u32(0x00C0FFEE) + u64(MAX_COUNTER)
                                + bytes(84)),
                unauthenticated('version 2', b'\x02' + bytes(m[1:])),
                unauthenticated('unknown kind 0x21', b'\x01\x21' + bytes(m[2:])),
                unauthenticated('longer than 358 bytes', biggest + b'\0'),
                media_bad('rx_index of no accepted transmission', opus_cbr(s), counts=False, rx_index=0x00C0FFEF),
                unauthenticated('duplicate of the code 0 valid datagram (counter 42 already marked)', m),
            ],
            'replay_window': {'size': 128, 'sequence': replay_sequence()},
        },
        'invalid_tcp': [
            {'reason': 'tag altered', 'expected_counter': 0, 'tcp_bytes': hx(tcp(bytes(tag)))},
            {'reason': 'counter skips ahead', 'expected_counter': 0, 'tcp_bytes': hx(tcp(c1))},
            {'reason': 'length prefix 1 (below the 2-byte header)', 'tcp_prefix': hx(u16(1))},
            {'reason': 'length prefix 0', 'tcp_prefix': hx(u16(0))},
            {'reason': 'length prefix 513', 'tcp_prefix': hx(u16(513))},
            {'reason': 'HS_SESSION_1 of 49 bytes', 'tcp_bytes': hx(tcp(u8(VERSION) + u8(0x03) + bytes(47)))},
            {'reason': 'first frame with version 2: close without replying',
             'tcp_bytes': hx(tcp(u8(2) + u8(0x03) + bytes(48)))},
            {'reason': 'unknown kind 0x7F: close without replying', 'tcp_bytes': hx(tcp(u8(VERSION) + u8(0x7F)))},
        ],
        'valid_tcp': [{'note': 'length prefix 512 is the maximum', 'tcp_prefix': hx(u16(512))}],
    }


def main():
    check_noise_reference()
    OUT.mkdir(parents=True, exist_ok=True)
    for name_, data in [('handshake', handshake_vectors()), ('qr', qr_vectors()), ('prologue', prologue_vectors()),
                        ('keys', key_vectors()), ('control', control_vectors()), ('frames', frame_vectors())]:
        doc = {'spec': 'docs/protocol/v1.md', 'generator': 'tool/protocol_vectors.py', **data}
        (OUT / f'{name_}.json').write_text(json.dumps(doc, indent=2, ensure_ascii=False) + '\n')
    print(f'Noise reference vectors OK; wrote {OUT}')


if __name__ == '__main__':
    main()
