#include "PCMQueue.h"
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>

// One producer (HAL IOProc) and one consumer (AVAudioSourceNode).
// Allocation occurs only during setup. Neither callback locks, logs or allocates.
struct TonePCMQueue {
    float *data;
    uint32_t capacity, target;
    _Atomic uint64_t readIndex, writeIndex, received, dropped, underruns, invalid;
    _Atomic uint32_t peakMilli;
    bool primed; // Consumer-owned only.
};
TonePCMQueue *ToneQueueCreate(uint32_t capacity, uint32_t targetFrames) {
    if (!capacity || targetFrames >= capacity) return NULL;
    TonePCMQueue *q = calloc(1, sizeof(*q));
    if (!q) return NULL;
    q->data = calloc((size_t)capacity * 2, sizeof(float));
    if (!q->data) { free(q); return NULL; }
    q->capacity = capacity; q->target = targetFrames;
    atomic_init(&q->readIndex, 0); atomic_init(&q->writeIndex, 0);
    atomic_init(&q->received, 0); atomic_init(&q->dropped, 0);
    atomic_init(&q->underruns, 0); atomic_init(&q->invalid, 0); atomic_init(&q->peakMilli, 0);
    return q;
}
void ToneQueueDestroy(TonePCMQueue *q) { if (q) { free(q->data); free(q); } }
void ToneZeroBuffers(AudioBufferList *out) {
    if (!out) return;
    for (uint32_t i = 0; i < out->mNumberBuffers; ++i)
        if (out->mBuffers[i].mData) memset(out->mBuffers[i].mData, 0, out->mBuffers[i].mDataByteSize);
}
void ToneQueueWrite(TonePCMQueue *q, const AudioBufferList *in) {
    if (!q || !in) return;
    const float *left = NULL, *right = NULL;
    uint32_t frames = 0, stride = 1;
    // Strict stereo only: never accidentally read an extra device's microphone stream.
    if (in->mNumberBuffers == 1 && in->mBuffers[0].mNumberChannels == 2 && in->mBuffers[0].mData) {
        left = in->mBuffers[0].mData; right = left + 1; stride = 2;
        frames = in->mBuffers[0].mDataByteSize / (2 * sizeof(float));
    } else if (in->mNumberBuffers == 2 && in->mBuffers[0].mNumberChannels == 1 && in->mBuffers[1].mNumberChannels == 1 && in->mBuffers[0].mData && in->mBuffers[1].mData) {
        left = in->mBuffers[0].mData; right = in->mBuffers[1].mData;
        frames = in->mBuffers[0].mDataByteSize / sizeof(float);
        uint32_t n = in->mBuffers[1].mDataByteSize / sizeof(float); if (n < frames) frames = n;
    } else { atomic_fetch_add_explicit(&q->invalid, 1, memory_order_relaxed); return; }
    uint64_t w = atomic_load_explicit(&q->writeIndex, memory_order_relaxed);
    uint64_t r = atomic_load_explicit(&q->readIndex, memory_order_acquire);
    uint64_t freeFrames = q->capacity - (w - r);
    uint32_t n = frames < freeFrames ? frames : (uint32_t)freeFrames;
    float peak = 0;
    for (uint32_t i = 0; i < n; ++i) {
        size_t k = (size_t)((w + i) % q->capacity) * 2;
        float l = left[i * stride], rr = right[i * stride];
        q->data[k] = l; q->data[k + 1] = rr;
        peak = fmaxf(peak, fmaxf(fabsf(l), fabsf(rr)));
    }
    atomic_store_explicit(&q->writeIndex, w + n, memory_order_release);
    atomic_fetch_add_explicit(&q->received, frames, memory_order_relaxed);
    atomic_fetch_add_explicit(&q->dropped, frames - n, memory_order_relaxed);
    atomic_store_explicit(&q->peakMilli, (uint32_t)(fminf(peak, 1.0f)*1000), memory_order_relaxed);
}
uint32_t ToneQueueRead(TonePCMQueue *q, AudioBufferList *out, uint32_t frames) {
    ToneZeroBuffers(out);
    if (!q || !out) return 0;
    bool planar = out->mNumberBuffers == 2 && out->mBuffers[0].mNumberChannels == 1 && out->mBuffers[1].mNumberChannels == 1;
    bool interleaved = out->mNumberBuffers == 1 && out->mBuffers[0].mNumberChannels == 2;
    if (!planar && !interleaved) return 0;
    float *left = out->mBuffers[0].mData;
    float *right = planar ? out->mBuffers[1].mData : (left ? left + 1 : NULL);
    if (!left || !right) return 0;
    uint32_t maxFrames = out->mBuffers[0].mDataByteSize / (sizeof(float)*(planar ? 1 : 2));
    if (planar && out->mBuffers[1].mDataByteSize / sizeof(float) < maxFrames) maxFrames = out->mBuffers[1].mDataByteSize / sizeof(float);
    if (frames > maxFrames) frames = maxFrames;
    uint64_t r = atomic_load_explicit(&q->readIndex, memory_order_relaxed);
    uint64_t w = atomic_load_explicit(&q->writeIndex, memory_order_acquire);
    uint64_t available = w - r;
    // Keep bounded latency after clock drift or scheduling spikes. Consumer alone moves readIndex.
    if (available > (uint64_t)q->target * 4 + frames) {
        uint64_t skip = available - q->target - frames;
        r += skip; available -= skip;
        atomic_fetch_add_explicit(&q->dropped, skip, memory_order_relaxed);
    }
    if (!q->primed) {
        if (available < q->target + frames) return 0;
        q->primed = true;
    }
    uint32_t n = frames < available ? frames : (uint32_t)available;
    uint32_t stride = planar ? 1 : 2;
    for (uint32_t i = 0; i < n; ++i) {
        size_t k = (size_t)((r + i) % q->capacity) * 2;
        left[i * stride] = q->data[k]; right[i * stride] = q->data[k + 1];
    }
    atomic_store_explicit(&q->readIndex, r + n, memory_order_release);
    if (n < frames) { q->primed = false; atomic_fetch_add_explicit(&q->underruns, 1, memory_order_relaxed); }
    return n;
}
uint64_t ToneQueueReceived(TonePCMQueue *q) { return q ? atomic_load_explicit(&q->received, memory_order_relaxed) : 0; }
uint64_t ToneQueueDropped(TonePCMQueue *q) { return q ? atomic_load_explicit(&q->dropped, memory_order_relaxed) : 0; }
uint64_t ToneQueueUnderruns(TonePCMQueue *q) { return q ? atomic_load_explicit(&q->underruns, memory_order_relaxed) : 0; }
uint64_t ToneQueueInvalid(TonePCMQueue *q) { return q ? atomic_load_explicit(&q->invalid, memory_order_relaxed) : 0; }
float ToneQueuePeak(TonePCMQueue *q) { return q ? (float)atomic_load_explicit(&q->peakMilli, memory_order_relaxed)/1000 : 0; }

// Keep only a short history of peaks. The tap writes and the UI reads without locking.
struct ToneWaveform {
    uint32_t framesPerBin, pendingFrames;
    float pendingPeak;
    _Atomic uint64_t latest;
    _Atomic uint64_t bins[ToneWaveformBinCount];
};

ToneWaveform *ToneWaveformCreate(uint32_t framesPerBin) {
    if (!framesPerBin) return NULL;
    ToneWaveform *waveform = calloc(1, sizeof(*waveform));
    if (!waveform) return NULL;
    waveform->framesPerBin = framesPerBin;
    atomic_init(&waveform->latest, 0);
    for (uint32_t i = 0; i < ToneWaveformBinCount; ++i) atomic_init(&waveform->bins[i], 0);
    return waveform;
}

void ToneWaveformDestroy(ToneWaveform *waveform) { free(waveform); }

void ToneWaveformWrite(ToneWaveform *waveform, const AudioBufferList *input, uint32_t frames) {
    if (!waveform || !input || !input->mNumberBuffers) return;
    for (uint32_t i = 0; i < input->mNumberBuffers; ++i) {
        const AudioBuffer *buffer = &input->mBuffers[i];
        if (!buffer->mData || !buffer->mNumberChannels) return;
        uint32_t available = buffer->mDataByteSize / sizeof(float) / buffer->mNumberChannels;
        if (frames > available) frames = available;
    }

    uint64_t latest = atomic_load_explicit(&waveform->latest, memory_order_relaxed);
    for (uint32_t frame = 0; frame < frames; ++frame) {
        for (uint32_t i = 0; i < input->mNumberBuffers; ++i) {
            const AudioBuffer *buffer = &input->mBuffers[i];
            const float *samples = (const float *)buffer->mData + (size_t)frame * buffer->mNumberChannels;
            for (uint32_t channel = 0; channel < buffer->mNumberChannels; ++channel) {
                waveform->pendingPeak = fmaxf(waveform->pendingPeak, fabsf(samples[channel]));
            }
        }
        if (++waveform->pendingFrames == waveform->framesPerBin) {
            uint64_t peak = (uint64_t)(fminf(waveform->pendingPeak, 1) * UINT16_MAX);
            ++latest;
            // Sequence tags prevent a reader from displaying a bin overwritten during its snapshot.
            atomic_store_explicit(&waveform->bins[latest % ToneWaveformBinCount],
                                  (latest << 16) | peak, memory_order_relaxed);
            waveform->pendingFrames = 0;
            waveform->pendingPeak = 0;
        }
    }
    atomic_store_explicit(&waveform->latest, latest, memory_order_release);
}

uint64_t ToneWaveformRead(ToneWaveform *waveform, float *output) {
    uint64_t latest = atomic_load_explicit(&waveform->latest, memory_order_acquire);
    for (uint32_t i = 0; i < ToneWaveformBinCount; ++i) {
        uint64_t age = ToneWaveformBinCount - 1 - i;
        output[i] = 0;
        if (latest <= age) continue;
        uint64_t sequence = latest - age;
        uint64_t packed = atomic_load_explicit(&waveform->bins[sequence % ToneWaveformBinCount], memory_order_relaxed);
        if (packed >> 16 == sequence) output[i] = (float)(packed & UINT16_MAX) / UINT16_MAX;
    }
    return latest;
}
