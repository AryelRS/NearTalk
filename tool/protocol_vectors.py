#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Generates the NearTalk protocol v1 test vectors (docs/protocol/v1.md §15).

An independent reference for the wire format: the Dart codec (F1.6) must
reproduce every valid vector byte for byte and reject every invalid one.

    python3 -I tool/protocol_vectors.py     # needs the `cryptography` package

Output is deterministic: rerunning must not change test/fixtures/protocol/v1/.
"""
import base64
import ipaddress
import json
import pathlib
import struct

from cryptography.hazmat.primitives import hashes
from cryptography.hazmat.primitives.ciphers.aead import ChaCha20Poly1305
from cryptography.hazmat.primitives.kdf.hkdf import HKDF

OUT = pathlib.Path(__file__).resolve().parent.parent / 'test/fixtures/protocol/v1'
VERSION = 1
MAX_COUNTER = 1 << 48
KIND = {'CONTROL': 0x10, 'MEDIA': 0x20, 'VERSION_UNSUPPORTED': 0x7F}


def hx(b: bytes) -> str:
    return b.hex()


def sha256(b: bytes) -> bytes:
    h = hashes.Hash(hashes.SHA256())
    h.update(b)
    return h.finalize()


def hkdf(salt: bytes, ikm: bytes, info: bytes, length: int) -> bytes:
    return HKDF(hashes.SHA256(), length, salt, info).derive(ikm)


def noise_nonce(counter: int) -> bytes:
    return b'\0\0\0\0' + struct.pack('<Q', counter)


def seal(key: bytes, counter: int, ad: bytes, plaintext: bytes) -> bytes:
    assert 0 <= counter < MAX_COUNTER
    return ChaCha20Poly1305(key).encrypt(noise_nonce(counter), plaintext, ad)


# ---- QR payload (§4.2) ---------------------------------------------------------

def qr_payload(device_id, s_pub, psk, expires_in, port, addrs, version=VERSION):
    return (b'NTP' + bytes([version]) + device_id + s_pub + psk
            + struct.pack('>HHB', expires_in, port, len(addrs))
            + b''.join(ipaddress.IPv4Address(a).packed for a in addrs))


def qr_text(payload: bytes) -> str:
    return 'neartalk:' + base64.urlsafe_b64encode(payload).rstrip(b'=').decode()


DEVICE_ID = bytes(range(16))
S_PUB = bytes.fromhex('9a' * 32)
PSK = bytes.fromhex('5c' * 32)


def qr_vectors():
    good = qr_payload(DEVICE_ID, S_PUB, PSK, 120, 47110, ['192.168.3.7', '10.220.167.134'])
    base = dict(device_id=hx(DEVICE_ID), s_pub=hx(S_PUB), psk=hx(PSK), expires_in=120,
                port=47110, addrs=['192.168.3.7', '10.220.167.134'])

    def bad(reason, text):
        return {'reason': reason, 'text': text}

    def build(**over):
        f = dict(device_id=DEVICE_ID, s_pub=S_PUB, psk=PSK, expires_in=120, port=47110,
                 addrs=['192.168.3.7'])
        f.update(over)
        return qr_text(qr_payload(**f))

    return {
        'valid': [{'fields': base, 'payload': hx(good), 'text': qr_text(good)}],
        'invalid': [
            bad('prefix', 'neartalx:' + qr_text(good)[9:]),
            bad('base64url padding', qr_text(good) + '='),
            bad('not base64url', qr_text(good)[:-1] + '+'),
            bad('version 2', build(version=2)),
            bad('truncated', qr_text(good[:-1])),
            bad('trailing byte', qr_text(good + b'\0')),
            bad('no address', build(addrs=[])),
            bad('five addresses', build(addrs=['10.0.0.1'] * 5)),
            bad('public address', build(addrs=['8.8.8.8'])),
            bad('expires_in below 30', build(expires_in=29)),
            bad('expires_in above 600', build(expires_in=601)),
            bad('port 0', build(port=0)),
        ],
    }


# ---- Prologues and keys (§4.4, §5) ---------------------------------------------

def prologue_vectors():
    payload = bytes.fromhex(qr_vectors()['valid'][0]['payload'])
    return {
        'pairing': {'qr_payload': hx(payload),
                    'prologue': hx(b'NearTalk' + bytes([VERSION, 0x01]) + sha256(payload))},
        'session': {'prologue': hx(b'NearTalk' + bytes([VERSION, 0x02]))},
        'protocol_names': {'pairing': 'Noise_IKpsk1_25519_ChaChaPoly_SHA256',
                           'session': 'Noise_KK_25519_ChaChaPoly_SHA256'},
    }


def sas(h: bytes) -> dict:
    raw = hkdf(b'', h, b'NearTalk SAS v1', 8)
    digits = f'{int.from_bytes(raw, "big") % 10**15:015d}'
    return {'h': hx(h), 'sas_bytes': hx(raw), 'digits': digits,
            'display': ' '.join(digits[i:i + 3] for i in range(0, 15, 3))}


def key_vectors():
    k = bytes.fromhex('11' * 16 + '22' * 16)
    h = bytes.fromhex('a5' * 32)
    # A transcript hash whose SAS has a leading zero, to pin the padding.
    padded = next(sas(sha256(bytes([i]))) for i in range(256)
                  if sas(sha256(bytes([i])))['digits'][0] == '0')
    return {
        'derive': [{'k': hx(k), 'h': hx(h),
                    'k_control': hx(hkdf(h, k, b'NearTalk v1 control', 32)),
                    'k_media': hx(hkdf(h, k, b'NearTalk v1 media', 32))}],
        'sas': [sas(h), padded],
    }


# ---- Control messages (§9) -----------------------------------------------------

def u32(v): return struct.pack('>I', v)
def u16(v): return struct.pack('>H', v)
def u8(v): return bytes([v])


def str8(s: bytes) -> bytes:
    return u8(len(s)) + s


SID = 0x0A1B2C3D
H32 = bytes.fromhex('c3' * 32)


def control_vectors():
    valid = [
        ('STATUS', {'state': 0}, u8(0x01) + u8(0)),
        ('STATUS', {'state': 1}, u8(0x01) + u8(1)),
        ('TX_REQUEST', {'session_id': SID, 'codec': 1, 'frame_ms': 20, 'bitrate_kbps': 24, 'flags': 1},
         u8(0x02) + u32(SID) + u8(1) + u8(20) + u8(24) + u8(1)),
        ('TX_ACCEPT', {'session_id': SID, 'rx_index': 0x00C0FFEE, 'media_port': 47111},
         u8(0x03) + u32(SID) + u32(0x00C0FFEE) + u16(47111)),
        ('TX_REJECT', {'session_id': SID}, u8(0x04) + u32(SID)),
        ('TX_END', {'session_id': SID, 'last_frame_seq': 149, 'reason': 0},
         u8(0x05) + u32(SID) + u32(149) + u8(0)),
        ('TX_STOP', {'session_id': SID}, u8(0x06) + u32(SID)),
        ('BUZZ', {'buzz_id': 7}, u8(0x07) + u32(7)),
        ('UNPAIR', {}, u8(0x08)),
        ('CLOSE', {'reason': 0}, u8(0x09) + u8(0)),
        ('ERROR', {'code': 3, 'ref_msg_type': 2}, u8(0x0A) + u8(3) + u8(2)),
        ('RX_REPORT', {'session_id': SID, 'loss_permille': 85, 'jitter_ms': 12},
         u8(0x87) + u32(SID) + u16(85) + u16(12)),
        ('PAIR_HELLO', {'device_id': hx(DEVICE_ID), 'display_name': 'Ana María'},
         u8(0x20) + DEVICE_ID + str8('Ana María'.encode())),
        ('PAIR_HELLO', {'device_id': hx(DEVICE_ID), 'display_name': ''},
         u8(0x20) + DEVICE_ID + str8(b'')),
        ('PAIR_CONFIRM', {'h': hx(H32)}, u8(0x21) + H32),
        ('PAIR_COMMIT', {'h': hx(H32)}, u8(0x22) + H32),
        ('PAIR_COMMIT_ACK', {'h': hx(H32)}, u8(0x23) + H32),
        ('PAIR_ABORT', {}, u8(0x24)),
    ]
    invalid = [
        ('empty', b'', 'malformed'),
        ('STATUS state 3', u8(0x01) + u8(3), 'malformed'),
        ('STATUS trailing byte', u8(0x01) + u8(0) + u8(0), 'malformed'),
        ('TX_REQUEST codec 2', u8(0x02) + u32(SID) + u8(2) + u8(20) + u8(24) + u8(1), 'malformed'),
        ('TX_REQUEST frame_ms 30', u8(0x02) + u32(SID) + u8(1) + u8(30) + u8(24) + u8(1), 'malformed'),
        ('TX_REQUEST bitrate 5', u8(0x02) + u32(SID) + u8(1) + u8(20) + u8(5) + u8(1), 'malformed'),
        ('TX_REQUEST reserved flag', u8(0x02) + u32(SID) + u8(1) + u8(20) + u8(24) + u8(3), 'malformed'),
        ('TX_ACCEPT media_port 0', u8(0x03) + u32(SID) + u32(1) + u16(0), 'malformed'),
        ('TX_END reason 4', u8(0x05) + u32(SID) + u32(0) + u8(4), 'malformed'),
        ('TX_REJECT truncated', u8(0x04) + u32(SID)[:3], 'malformed'),
        ('CLOSE reason 3', u8(0x09) + u8(3), 'malformed'),
        ('ERROR code 0', u8(0x0A) + u8(0) + u8(2), 'malformed'),
        ('RX_REPORT loss above 1000', u8(0x87) + u32(SID) + u16(1001) + u16(0), 'malformed'),
        ('PAIR_HELLO name of 65 bytes', u8(0x20) + DEVICE_ID + str8(b'a' * 65), 'malformed'),
        ('PAIR_HELLO length beyond body', u8(0x20) + DEVICE_ID + u8(5) + b'abc', 'malformed'),
        ('PAIR_HELLO invalid UTF-8', u8(0x20) + DEVICE_ID + str8(b'\xff\xfe'), 'malformed'),
        ('PAIR_HELLO NUL character', u8(0x20) + DEVICE_ID + str8(b'a\0b'), 'malformed'),
        ('PAIR_CONFIRM short h', u8(0x21) + H32[:31], 'malformed'),
        ('unknown type 0x30', u8(0x30) + b'\x01', 'unsupported_message'),
    ]
    return {
        'valid': [{'name': n, 'fields': f, 'plaintext': hx(p)} for n, f, p in valid],
        'ignorable': [{'reason': 'unknown type with the high bit set: drop and continue',
                       'plaintext': hx(u8(0x90) + b'\x01\x02')}],
        'invalid': [{'reason': r, 'plaintext': hx(p), 'error': e} for r, p, e in invalid],
    }


# ---- Frames and datagrams (§6) -------------------------------------------------

KEY = bytes.fromhex('0f' * 32)


def control_frame(counter: int, plaintext: bytes, key=KEY) -> bytes:
    header = u8(VERSION) + u8(KIND['CONTROL']) + struct.pack('>Q', counter)
    return header + seal(key, counter, header, plaintext)


def media_datagram(rx_index, counter, session_id, frame_seq, frame_ms, opus, key=KEY):
    header = u8(VERSION) + u8(KIND['MEDIA']) + u32(rx_index) + struct.pack('>Q', counter)
    frame = u32(session_id) + u32(frame_seq) + u8(frame_ms) + opus
    return header + seal(key, counter, header, frame)


def frame_vectors():
    status = u8(0x01) + u8(0)
    tx_end = u8(0x05) + u32(SID) + u32(149) + u8(0)
    opus = bytes(range(1, 61))  # 60 bytes, a typical 24 kb/s frame
    c0 = control_frame(0, status)
    c1 = control_frame(1, tx_end)
    m = media_datagram(0x00C0FFEE, 42, SID, 7, 20, opus)
    flipped_tag = bytearray(c0)
    flipped_tag[-1] ^= 1
    flipped_header = bytearray(m)
    flipped_header[5] ^= 1  # rx_index is authenticated as AD
    versions = u8(1) + u8(KIND['VERSION_UNSUPPORTED']) + u8(1) + u8(1)
    return {
        'key': hx(KEY),
        'control': [
            {'counter': 0, 'plaintext': hx(status), 'frame': hx(c0),
             'tcp_bytes': hx(u16(len(c0)) + c0)},
            {'counter': 1, 'plaintext': hx(tx_end), 'frame': hx(c1),
             'tcp_bytes': hx(u16(len(c1)) + c1)},
        ],
        'media': [
            {'rx_index': 0x00C0FFEE, 'counter': 42, 'session_id': SID, 'frame_seq': 7,
             'frame_ms': 20, 'opus': hx(opus), 'datagram': hx(m)},
        ],
        'invalid': [
            {'reason': 'tag altered', 'plane': 'tcp', 'expected_counter': 0, 'frame': hx(bytes(flipped_tag))},
            {'reason': 'counter skips ahead', 'plane': 'tcp', 'expected_counter': 0, 'frame': hx(c1)},
            {'reason': 'header altered (AD)', 'plane': 'udp', 'datagram': hx(bytes(flipped_header))},
            {'reason': 'counter 2^48', 'plane': 'udp', 'datagram': hx(
                u8(VERSION) + u8(KIND['MEDIA']) + u32(1) + struct.pack('>Q', MAX_COUNTER) + bytes(26))},
            {'reason': 'datagram above 439 bytes', 'plane': 'udp',
             'datagram': hx(media_datagram(1, 0, SID, 0, 20, bytes(401)))},
            {'reason': 'TCP length 513', 'plane': 'tcp', 'tcp_prefix': hx(u16(513))},
            {'reason': 'TCP length 0', 'plane': 'tcp', 'tcp_prefix': hx(u16(0))},
        ],
        'version_unsupported': {
            'received_first_frame': hx(u8(2) + u8(0x03) + bytes(48)),
            'reply_tcp_bytes': hx(u16(len(versions)) + versions),
        },
    }


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for name, data in [('qr', qr_vectors()), ('prologue', prologue_vectors()), ('keys', key_vectors()),
                       ('control', control_vectors()), ('frames', frame_vectors())]:
        doc = {'spec': 'docs/protocol/v1.md', 'generator': 'tool/protocol_vectors.py', **data}
        (OUT / f'{name}.json').write_text(json.dumps(doc, indent=2, ensure_ascii=False) + '\n')
    print(f'wrote {OUT}')


if __name__ == '__main__':
    main()
