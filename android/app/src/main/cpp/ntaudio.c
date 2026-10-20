// SPDX-License-Identifier: GPL-3.0-or-later
// NearTalk audio engine (ADR-0008): AAudio capture/playback + libopus 1.6.1.
// Driven from a dedicated Dart isolate via dart:ffi (R-002).
//
// Capture: AAudio input preset VOICE_COMMUNICATION (AEC + noise suppression),
// encodes 20 ms frames (48 kHz mono = 960 samples) with Opus CBR and pads to
// constant size S (RFC 6716 §3.2.5, DP-016).
//
// Playback: USAGE_MEDIA (DP-014) with adaptive jitter buffer (40 ms start,
// 120 ms ceiling per ADR-0008 / performance budget), Opus in-band FEC and PLC.
// Soft limiter on output to protect against feedback screeching (R-019).
//
// Ephemeral audio invariant: Zero persistence to storage (INV-001, ADR-0005).

#include <aaudio/AAudio.h>
#include <android/log.h>
#include <errno.h>
#include <opus.h>
#include <pthread.h>
#include <stdint.h>
#include <string.h>
#include <time.h>

#define TAG "ntaudio"
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, TAG, __VA_ARGS__)

#define RATE 48000
#define FRAME 960 // 20 ms @ 48 kHz
#define MAX_PACKET 400
#define TXQ 64 // capture queue, in packets
#define JB 64  // jitter buffer slots
#define MAX_SAMPLES 8192
#define MAX_TARGET 6 // adaptive jitter buffer ceiling: 120 ms (6 * 20 ms)

static int64_t now_ns(void) {
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return (int64_t)t.tv_sec * 1000000000LL + t.tv_nsec;
}

int64_t nt_now_ns(void) { return now_ns(); }

// CLOCK_MONOTONIC time at which stream frame `pos` reaches microphone or speaker.
static int pos_time(AAudioStream *s, int64_t pos, int64_t *out) {
  int64_t fp, tn;
  if (AAudioStream_getTimestamp(s, CLOCK_MONOTONIC, &fp, &tn) != AAUDIO_OK) {
    return 0;
  }
  *out = tn + (pos - fp) * 1000000000LL / RATE;
  return 1;
}

// ---- Capture (Tx) -----------------------------------------------------------

typedef struct {
  uint32_t seq;
  int64_t capture_ns; // first sample at microphone; 0 if unknown
  int64_t ready_ns;   // packet encoded and ready
  int32_t len;
  int64_t mean_square; // Local visual metering; never sent over the network.
  uint8_t data[MAX_PACKET];
} TxPacket;

static struct {
  AAudioStream *stream;
  OpusEncoder *enc;
  int16_t acc[FRAME];
  int acc_len;
  int64_t acc_pos, pos;
  uint32_t seq;
  TxPacket q[TXQ];
  uint32_t head, tail;
  pthread_mutex_t m;
  pthread_cond_t c;
  TxPacket out; // last packet popped by Dart
  int64_t encoded, dropped, no_ts, encode_ns;
  int32_t target_size; // constant frame size S (DP-016)
  int tone;            // 440 Hz test tone if enabled
  uint32_t tone_pos;
  int64_t mic_peak, mic_sq, mic_n;
} tx = {.m = PTHREAD_MUTEX_INITIALIZER, .c = PTHREAD_COND_INITIALIZER};

static aaudio_data_callback_result_t on_capture(AAudioStream *s, void *user,
                                                void *data, int32_t n) {
  (void)user;
  const int16_t *in = data;
  for (int i = 0; i < n; i++) {
    int64_t v = in[i];
    if (v < 0) v = -v;
    if (v > tx.mic_peak) tx.mic_peak = v;
    tx.mic_sq += v * v;
  }
  tx.mic_n += n;

  for (int i = 0; i < n;) {
    if (tx.acc_len == 0) tx.acc_pos = tx.pos + i;
    int k = FRAME - tx.acc_len;
    if (k > n - i) k = n - i;
    memcpy(tx.acc + tx.acc_len, in + i, (size_t)k * sizeof(int16_t));
    tx.acc_len += k;
    i += k;
    if (tx.acc_len < FRAME) break;
    tx.acc_len = 0;

    int64_t frame_square = 0;
    for (int j = 0; j < FRAME; j++) {
      int64_t sample = tx.acc[j];
      frame_square += sample * sample;
    }

    if (tx.tone) {
      // 440 Hz triangle at -30 dBFS
      for (int j = 0; j < FRAME; j++, tx.tone_pos++) {
        float x = (float)(tx.tone_pos % 4800) / 4800.0f * 44.0f;
        x -= (float)(int)x;
        float tri = x < 0.5f ? 4 * x - 1 : 3 - 4 * x;
        tx.acc[j] = (int16_t)(tri * 1036);
      }
    }

    TxPacket p;
    p.mean_square = frame_square / FRAME;
    int64_t t0 = now_ns();
    p.len = opus_encode(tx.enc, tx.acc, FRAME, p.data, MAX_PACKET);
    p.ready_ns = now_ns();
    if (p.len < 0) continue;

    // Pad to constant size S (RFC 6716 §3.2.5, DP-016)
    if (tx.target_size > 0 && p.len < tx.target_size && tx.target_size <= MAX_PACKET) {
      if (opus_packet_pad(p.data, p.len, tx.target_size) == OPUS_OK) {
        p.len = tx.target_size;
      }
    }

    tx.encode_ns += p.ready_ns - t0;
    tx.encoded++;
    if (!pos_time(s, tx.acc_pos, &p.capture_ns)) {
      p.capture_ns = 0;
      tx.no_ts++;
    }
    p.seq = tx.seq++;

    pthread_mutex_lock(&tx.m);
    if (tx.head - tx.tail < TXQ) {
      tx.q[tx.head % TXQ] = p;
      tx.head++;
      pthread_cond_signal(&tx.c);
    } else {
      tx.dropped++;
    }
    pthread_mutex_unlock(&tx.m);
  }
  tx.pos += n;
  return AAUDIO_CALLBACK_RESULT_CONTINUE;
}

static AAudioStreamBuilder *builder(aaudio_direction_t dir) {
  AAudioStreamBuilder *b;
  if (AAudio_createStreamBuilder(&b) != AAUDIO_OK) return NULL;
  AAudioStreamBuilder_setDirection(b, dir);
  AAudioStreamBuilder_setSampleRate(b, RATE);
  AAudioStreamBuilder_setChannelCount(b, 1);
  AAudioStreamBuilder_setFormat(b, AAUDIO_FORMAT_PCM_I16);
  AAudioStreamBuilder_setPerformanceMode(b, AAUDIO_PERFORMANCE_MODE_LOW_LATENCY);
  return b;
}

int32_t nt_tx_start(int32_t bitrate, int32_t fec, int32_t loss_pct,
                    int32_t complexity, int32_t target_size, int32_t tone) {
  int err;
  tx.enc = opus_encoder_create(RATE, 1, OPUS_APPLICATION_VOIP, &err);
  if (err != OPUS_OK) return -1000 + err;

  opus_encoder_ctl(tx.enc, OPUS_SET_BITRATE(bitrate));
  opus_encoder_ctl(tx.enc, OPUS_SET_VBR(0)); // CBR (DP-016)
  opus_encoder_ctl(tx.enc, OPUS_SET_DTX(0)); // No DTX in 1:1
  opus_encoder_ctl(tx.enc, OPUS_SET_INBAND_FEC(fec));
  opus_encoder_ctl(tx.enc, OPUS_SET_PACKET_LOSS_PERC(loss_pct));
  opus_encoder_ctl(tx.enc, OPUS_SET_COMPLEXITY(complexity));
  opus_encoder_ctl(tx.enc, OPUS_SET_SIGNAL(OPUS_SIGNAL_VOICE));

  tx.acc_len = 0;
  tx.pos = tx.acc_pos = 0;
  tx.seq = tx.head = tx.tail = 0;
  tx.encoded = tx.dropped = tx.no_ts = tx.encode_ns = 0;
  tx.target_size = target_size;
  tx.tone = tone;
  tx.tone_pos = 0;
  tx.mic_peak = tx.mic_sq = tx.mic_n = 0;

  AAudioStreamBuilder *b = builder(AAUDIO_DIRECTION_INPUT);
  if (!b) return -999;
  AAudioStreamBuilder_setInputPreset(b, AAUDIO_INPUT_PRESET_VOICE_COMMUNICATION);
  AAudioStreamBuilder_setDataCallback(b, on_capture, NULL);
  aaudio_result_t r = AAudioStreamBuilder_openStream(b, &tx.stream);
  AAudioStreamBuilder_delete(b);
  if (r != AAUDIO_OK) {
    LOGE("capture open: %s", AAudio_convertResultToText(r));
    opus_encoder_destroy(tx.enc);
    tx.enc = NULL;
    return r;
  }
  return AAudioStream_requestStart(tx.stream);
}

void nt_tx_set_loss_perc(int32_t loss_pct) {
  if (tx.enc) {
    opus_encoder_ctl(tx.enc, OPUS_SET_PACKET_LOSS_PERC(loss_pct));
  }
}

int32_t nt_tx_pop(int32_t timeout_ms) {
  pthread_mutex_lock(&tx.m);
  if (tx.head == tx.tail) {
    struct timespec dl;
    clock_gettime(CLOCK_REALTIME, &dl);
    dl.tv_sec += timeout_ms / 1000;
    dl.tv_nsec += (long)(timeout_ms % 1000) * 1000000L;
    if (dl.tv_nsec >= 1000000000L) {
      dl.tv_sec++;
      dl.tv_nsec -= 1000000000L;
    }
    int rc = 0;
    while (tx.head == tx.tail && rc != ETIMEDOUT) {
      rc = pthread_cond_timedwait(&tx.c, &tx.m, &dl);
    }
  }
  int32_t len = 0;
  if (tx.head != tx.tail) {
    tx.out = tx.q[tx.tail % TXQ];
    tx.tail++;
    len = tx.out.len;
  }
  pthread_mutex_unlock(&tx.m);
  return len;
}

const uint8_t *nt_tx_data(void) { return tx.out.data; }

static int64_t tx_meta[4];
const int64_t *nt_tx_meta(void) {
  tx_meta[0] = tx.out.seq;
  tx_meta[1] = tx.out.capture_ns;
  tx_meta[2] = tx.out.ready_ns;
  tx_meta[3] = tx.out.mean_square;
  return tx_meta;
}

static int64_t tx_stats[14];
const int64_t *nt_tx_stop(void) {
  memset(tx_stats, 0, sizeof tx_stats);
  if (tx.stream) {
    AAudioStream_requestStop(tx.stream);
    tx_stats[4] = AAudioStream_getXRunCount(tx.stream);
    tx_stats[5] = AAudioStream_getSampleRate(tx.stream);
    tx_stats[6] = AAudioStream_getFramesPerBurst(tx.stream);
    tx_stats[7] = AAudioStream_getBufferSizeInFrames(tx.stream);
    tx_stats[8] = AAudioStream_getInputPreset(tx.stream);
    tx_stats[9] = AAudioStream_getSharingMode(tx.stream);
    tx_stats[10] = AAudioStream_getPerformanceMode(tx.stream);
    AAudioStream_close(tx.stream);
    tx.stream = NULL;
  }
  if (tx.enc) {
    opus_encoder_destroy(tx.enc);
    tx.enc = NULL;
  }
  tx_stats[0] = tx.encoded;
  tx_stats[1] = tx.dropped;
  tx_stats[2] = tx.no_ts;
  tx_stats[3] = tx.encode_ns;
  tx_stats[11] = tx.mic_peak;
  tx_stats[12] = tx.mic_n ? tx.mic_sq / tx.mic_n : 0;
  tx_stats[13] = tx.tone;

  // Zero-memory hygiene (ADR-0005)
  memset(&tx.q, 0, sizeof tx.q);
  memset(&tx.out, 0, sizeof tx.out);
  memset(tx.acc, 0, sizeof tx.acc);

  return tx_stats;
}

// ---- Playback (Rx) ----------------------------------------------------------

typedef struct {
  uint32_t seq;
  int present;
  int64_t capture_ns;
  int64_t arrival_ns;
  int32_t len;
  uint8_t data[MAX_PACKET];
} RxSlot;

static struct {
  AAudioStream *stream;
  OpusDecoder *dec;
  RxSlot jb[JB];
  uint32_t next, highest, end_seq;
  int have_any, started, ended;
  int fec, mute, adaptive;
  int target, min_target, target_max;
  int over, insert;
  int64_t last_change_ns;
  int trimmed, inserted;
  int16_t pcm[FRAME];
  int pcm_off, pcm_len;
  int64_t pos;
  int64_t received, played, fec_frames, plc_frames, late, dup, too_far;
  int64_t underruns, decode_ns, decoded;
  int64_t out_peak, out_sq, out_n;
  int64_t mean_square; // Local visual metering of decoded PCM
  uint8_t in[MAX_PACKET]; // staging area for Dart
  pthread_mutex_t m;
  int64_t lat[3 * MAX_SAMPLES];
  int nlat;
} rx = {.m = PTHREAD_MUTEX_INITIALIZER};

uint8_t *nt_rx_buffer(void) { return rx.in; }

void nt_rx_push(uint32_t seq, int64_t capture_ns, int32_t len) {
  if (len <= 0 || len > MAX_PACKET) return;
  pthread_mutex_lock(&rx.m);
  rx.received++;
  if (!rx.have_any) {
    rx.have_any = 1;
    rx.next = rx.highest = seq;
  }
  int32_t ahead = (int32_t)(seq - rx.next);
  if (ahead < 0 && rx.started) {
    rx.late++;
    if (rx.adaptive && rx.target < MAX_TARGET) {
      rx.target++;
      rx.insert++;
      rx.last_change_ns = now_ns();
      if (rx.target > rx.target_max) rx.target_max = rx.target;
    }
  } else if (ahead >= JB) {
    rx.too_far++;
  } else {
    if (ahead < 0) rx.next = seq;
    RxSlot *s = &rx.jb[seq % JB];
    if (s->present && s->seq == seq) {
      rx.dup++;
    } else {
      s->present = 1;
      s->seq = seq;
      s->capture_ns = capture_ns;
      s->arrival_ns = now_ns();
      s->len = len;
      memcpy(s->data, rx.in, (size_t)len);
    }
    if ((int32_t)(seq - rx.highest) > 0) rx.highest = seq;
  }
  pthread_mutex_unlock(&rx.m);
}

void nt_rx_end(uint32_t last_seq) {
  pthread_mutex_lock(&rx.m);
  rx.end_seq = last_seq;
  rx.ended = 1;
  pthread_mutex_unlock(&rx.m);
}

static int next_frame(AAudioStream *s, int64_t out_pos) {
  RxSlot copy;
  int mode; // 0 packet, 1 FEC, 2 concealment (PLC)
  pthread_mutex_lock(&rx.m);
  if (!rx.started) {
    if (!rx.have_any || (int32_t)(rx.highest - rx.next) + 1 < rx.target) {
      pthread_mutex_unlock(&rx.m);
      return 0;
    }
    rx.started = 1;
  }
  if (rx.ended && (int32_t)(rx.next - rx.end_seq) > 0) {
    pthread_mutex_unlock(&rx.m);
    return 0;
  }
  int inserting = 0;
  if (rx.adaptive) {
    int64_t now = now_ns();
    if (now - rx.last_change_ns > 10000000000LL && rx.target > rx.min_target) {
      rx.target--;
      rx.last_change_ns = now;
    }
    if (rx.insert > 0) {
      rx.insert--;
      rx.inserted++;
      inserting = 1;
    } else if ((int32_t)(rx.highest - rx.next) + 1 > rx.target + 1) {
      if (++rx.over >= 5) {
        rx.jb[rx.next % JB].present = 0;
        rx.next++;
        rx.trimmed++;
        rx.over = 0;
      }
    } else {
      rx.over = 0;
    }
  }
  uint32_t seq = inserting ? rx.next : rx.next++;
  int beyond = (int32_t)(seq - rx.highest) > 0;
  RxSlot *cur = &rx.jb[seq % JB];
  RxSlot *nxt = &rx.jb[(seq + 1) % JB];
  if (inserting) {
    mode = 2; // conceal one frame without advancing seq
  } else if (cur->present && cur->seq == seq) {
    copy = *cur;
    cur->present = 0;
    mode = 0;
  } else if (rx.fec && nxt->present && nxt->seq == seq + 1) {
    copy = *nxt;
    mode = 1;
  } else {
    mode = 2;
  }
  pthread_mutex_unlock(&rx.m);

  int64_t t0 = now_ns();
  int r = mode == 2 ? opus_decode(rx.dec, NULL, 0, rx.pcm, FRAME, 0)
                    : opus_decode(rx.dec, copy.data, copy.len, rx.pcm, FRAME,
                                  mode == 1);
  rx.decode_ns += now_ns() - t0;
  rx.decoded++;
  if (r != FRAME) memset(rx.pcm, 0, sizeof rx.pcm);

  int64_t frame_square = 0;
  // Soft limiter to prevent acoustic clipping or loud feedback pops (R-019)
  for (int j = 0; j < FRAME; j++) {
    int32_t val = rx.pcm[j];
    if (val > 30000) val = 30000;
    else if (val < -30000) val = -30000;
    rx.pcm[j] = (int16_t)val;

    int64_t abs_v = val < 0 ? -val : val;
    if (abs_v > rx.out_peak) rx.out_peak = abs_v;
    rx.out_sq += abs_v * abs_v;
    frame_square += (int64_t)rx.pcm[j] * rx.pcm[j];
  }
  rx.out_n += FRAME;

  if (mode == 0) rx.played++;
  if (mode == 1) rx.fec_frames++;
  if (mode == 2 && !inserting) {
    rx.plc_frames++;
    if (beyond) rx.underruns++;
  }
  if (mode == 0 && copy.capture_ns && rx.nlat < MAX_SAMPLES) {
    int64_t t;
    if (pos_time(s, out_pos, &t)) {
      rx.lat[3 * rx.nlat] = copy.capture_ns;
      rx.lat[3 * rx.nlat + 1] = copy.arrival_ns;
      rx.lat[3 * rx.nlat + 2] = t;
      rx.nlat++;
    }
  }
  if (rx.mute) {
    memset(rx.pcm, 0, sizeof rx.pcm);
    frame_square = 0;
  }
  pthread_mutex_lock(&rx.m);
  rx.mean_square = frame_square / FRAME;
  pthread_mutex_unlock(&rx.m);
  rx.pcm_off = 0;
  rx.pcm_len = FRAME;
  return 1;
}

static aaudio_data_callback_result_t on_play(AAudioStream *s, void *user,
                                             void *data, int32_t n) {
  (void)user;
  int16_t *out = data;
  for (int i = 0; i < n;) {
    if (rx.pcm_off == rx.pcm_len && !next_frame(s, rx.pos + i)) {
      memset(out + i, 0, (size_t)(n - i) * sizeof(int16_t));
      pthread_mutex_lock(&rx.m);
      rx.mean_square = 0;
      pthread_mutex_unlock(&rx.m);
      break;
    }
    int k = rx.pcm_len - rx.pcm_off;
    if (k > n - i) k = n - i;
    memcpy(out + i, rx.pcm + rx.pcm_off, (size_t)k * sizeof(int16_t));
    rx.pcm_off += k;
    i += k;
  }
  rx.pos += n;
  return AAUDIO_CALLBACK_RESULT_CONTINUE;
}

int32_t nt_rx_start(int32_t target_frames, int32_t fec, int32_t mute,
                    int32_t media, int32_t adaptive) {
  int err;
  rx.dec = opus_decoder_create(RATE, 1, &err);
  if (err != OPUS_OK) return -1000 + err;

  memset(rx.jb, 0, sizeof rx.jb);
  rx.have_any = rx.started = rx.ended = 0;
  rx.fec = fec;
  rx.mute = mute;
  rx.target = target_frames < 1 ? 1 : target_frames;
  rx.min_target = rx.target_max = rx.target;
  rx.adaptive = adaptive;
  rx.over = rx.insert = 0;
  rx.last_change_ns = now_ns();
  rx.trimmed = rx.inserted = 0;
  rx.pcm_off = rx.pcm_len = 0;
  rx.pos = 0;
  rx.received = rx.played = rx.fec_frames = rx.plc_frames = 0;
  rx.late = rx.dup = rx.too_far = rx.decode_ns = rx.decoded = rx.nlat = 0;
  rx.underruns = 0;
  rx.out_peak = rx.out_sq = rx.out_n = 0;
  rx.mean_square = 0;

  AAudioStreamBuilder *b = builder(AAUDIO_DIRECTION_OUTPUT);
  if (!b) return -999;
  AAudioStreamBuilder_setUsage(b, media ? AAUDIO_USAGE_MEDIA
                                        : AAUDIO_USAGE_VOICE_COMMUNICATION);
  AAudioStreamBuilder_setContentType(b, AAUDIO_CONTENT_TYPE_SPEECH);
  AAudioStreamBuilder_setDataCallback(b, on_play, NULL);
  aaudio_result_t r = AAudioStreamBuilder_openStream(b, &rx.stream);
  AAudioStreamBuilder_delete(b);
  if (r != AAUDIO_OK) {
    LOGE("playback open: %s", AAudio_convertResultToText(r));
    opus_decoder_destroy(rx.dec);
    rx.dec = NULL;
    return r;
  }
  AAudioStream_setBufferSizeInFrames(rx.stream,
                                     2 * AAudioStream_getFramesPerBurst(rx.stream));
  return AAudioStream_requestStart(rx.stream);
}

static int64_t rx_stats[23];
const int64_t *nt_rx_stop(void) {
  memset(rx_stats, 0, sizeof rx_stats);
  if (rx.stream) {
    AAudioStream_requestStop(rx.stream);
    rx_stats[9] = AAudioStream_getXRunCount(rx.stream);
    rx_stats[10] = AAudioStream_getSampleRate(rx.stream);
    rx_stats[11] = AAudioStream_getFramesPerBurst(rx.stream);
    rx_stats[12] = AAudioStream_getBufferSizeInFrames(rx.stream);
    rx_stats[14] = AAudioStream_getSharingMode(rx.stream);
    rx_stats[16] = AAudioStream_getPerformanceMode(rx.stream);
    AAudioStream_close(rx.stream);
    rx.stream = NULL;
  }
  if (rx.dec) {
    opus_decoder_destroy(rx.dec);
    rx.dec = NULL;
  }
  rx_stats[0] = rx.received;
  rx_stats[1] = rx.played;
  rx_stats[2] = rx.fec_frames;
  rx_stats[3] = rx.plc_frames;
  rx_stats[4] = rx.late;
  rx_stats[5] = rx.dup;
  rx_stats[6] = rx.too_far;
  rx_stats[7] = rx.decode_ns;
  rx_stats[8] = rx.decoded;
  rx_stats[13] = rx.nlat;
  rx_stats[15] = rx.underruns;
  rx_stats[17] = rx.out_peak;
  rx_stats[18] = rx.out_n ? rx.out_sq / rx.out_n : 0;
  rx_stats[19] = rx.trimmed;
  rx_stats[20] = rx.inserted;
  rx_stats[21] = rx.target_max;
  rx_stats[22] = rx.target;

  // Zero-memory hygiene (ADR-0005)
  rx.mean_square = 0;
  memset(rx.jb, 0, sizeof rx.jb);
  memset(rx.pcm, 0, sizeof rx.pcm);
  memset(rx.in, 0, sizeof rx.in);

  return rx_stats;
}

const int64_t *nt_rx_latency(void) { return rx.lat; }


int64_t nt_rx_mean_square(void) {
  pthread_mutex_lock(&rx.m);
  int64_t ms = rx.mean_square;
  pthread_mutex_unlock(&rx.m);
  return ms;
}
