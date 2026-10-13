// SPDX-License-Identifier: GPL-3.0-or-later
/// Opus packet TOC and frame structure validator (RFC 6716 §3, protocol v1 §6.3).
library;

import 'dart:typed_data';

/// Duration in milliseconds for an Opus configuration code (RFC 6716 Table 2).
int? opusConfigFrameDurationMs(int config) {
  if (config < 0 || config > 31) return null;
  if (config <= 11) {
    // SILK modes: NB, MB, WB (10, 20, 40, 60 ms)
    const silkMs = [10, 20, 40, 60];
    return silkMs[config % 4];
  }
  if (config <= 15) {
    // Hybrid modes: SWB, FB (10, 20 ms)
    return (config % 2 == 0) ? 10 : 20;
  }
  // CELT modes: NB, WB, SWB, FB (2.5, 5, 10, 20 ms)
  const celtMs = [2, 5, 10, 20];
  return celtMs[config % 4];
}

/// Validates that [packet] conforms to protocol v1 §6.3:
/// - Exactly [expectedSize] bytes (constant CBR size S, DP-016).
/// - Mono channel.
/// - Exactly 1 frame (code 0 or code 3 with M=1).
/// - Frame duration matches [expectedFrameMs].
bool isValidOpusPacket(
  Uint8List packet, {
  required int expectedSize,
  required int expectedFrameMs,
}) {
  if (packet.length != expectedSize || packet.isEmpty) {
    return false;
  }

  final toc = packet[0];
  final config = (toc >> 3) & 0x1F;
  final isStereo = (toc & 0x04) != 0;
  if (isStereo) return false;

  final code = toc & 0x03;
  if (code == 1 || code == 2) {
    // Code 1: two frames of equal size. Code 2: two frames of different sizes.
    return false;
  }
  if (code == 3) {
    // Arbitrary number of frames. Byte 1 contains M in bits 5..0 (RFC 6716 §3.2.5).
    if (packet.length < 2) return false;
    final countByte = packet[1];
    final frameCount = countByte & 0x3F;
    if (frameCount != 1) return false;
  }

  final durationMs = opusConfigFrameDurationMs(config);
  if (durationMs != expectedFrameMs) {
    return false;
  }

  return true;
}
