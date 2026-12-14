#ifndef TEST_CORE_AUDIO_H
#define TEST_CORE_AUDIO_H
#include <stdint.h>
// Portable test-only stand-in for the fields used by PCMQueue.c.
// This is NOT a replacement for Apple SDK headers and is never part of the app target.
typedef struct { uint32_t mNumberChannels; uint32_t mDataByteSize; void *mData; } AudioBuffer;
typedef struct { uint32_t mNumberBuffers; AudioBuffer mBuffers[2]; } AudioBufferList;
#endif
