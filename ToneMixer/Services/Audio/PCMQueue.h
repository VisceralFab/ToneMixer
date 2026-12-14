#ifndef TonePCMQueue_h
#define TonePCMQueue_h
#include <stdint.h>
#include <stdbool.h>
#include <CoreAudio/CoreAudio.h>

typedef struct TonePCMQueue TonePCMQueue;
TonePCMQueue *ToneQueueCreate(uint32_t capacity, uint32_t targetFrames);
void ToneQueueDestroy(TonePCMQueue *queue);
void ToneQueueWrite(TonePCMQueue *queue, const AudioBufferList *input);
uint32_t ToneQueueRead(TonePCMQueue *queue, AudioBufferList *output, uint32_t frames);
void ToneZeroBuffers(AudioBufferList *output);
uint64_t ToneQueueReceived(TonePCMQueue *queue);
uint64_t ToneQueueDropped(TonePCMQueue *queue);
uint64_t ToneQueueUnderruns(TonePCMQueue *queue);
uint64_t ToneQueueInvalid(TonePCMQueue *queue);
float ToneQueuePeak(TonePCMQueue *queue);

typedef struct ToneWaveform ToneWaveform;
enum { ToneWaveformBinCount = 144 };
ToneWaveform *ToneWaveformCreate(uint32_t framesPerBin);
void ToneWaveformDestroy(ToneWaveform *waveform);
void ToneWaveformWrite(ToneWaveform *waveform, const AudioBufferList *input, uint32_t frames);
uint64_t ToneWaveformRead(ToneWaveform *waveform, float *output);
#endif
