#include "PCMQueue.h"
#include <assert.h>
#include <stdio.h>
#include <math.h>
int main(void) {
    TonePCMQueue *q = ToneQueueCreate(32, 4);
    assert(q);
    float in[16];
    for (int i=0;i<8;i++){in[2*i]=i/10.0f;in[2*i+1]=-i/10.0f;}
    float l[4],r[4];
    AudioBufferList input={1,{{2,sizeof(in),in}}};
    AudioBufferList output={2,{{1,sizeof(l),l},{1,sizeof(r),r}}};
    assert(ToneQueueRead(q,&output,4)==0);
    ToneQueueWrite(q,&input);
    assert(ToneQueueReceived(q)==8);
    assert(ToneQueueRead(q,&output,4)==4);
    for(int i=0;i<4;i++){assert(fabsf(l[i]-i/10.0f)<1e-6);assert(fabsf(r[i]+i/10.0f)<1e-6);}
    assert(ToneQueueRead(q,&output,4)==4);
    assert(ToneQueueRead(q,&output,4)==0);
    assert(ToneQueueUnderruns(q)==1);
    assert(fabsf(ToneQueuePeak(q)-0.7f)<0.002f);
    // Planar capture -> interleaved output.
    float a[8],b[8],dst[8];
    for(int i=0;i<8;i++){a[i]=0.1f*i;b[i]=-a[i];}
    AudioBufferList planar={2,{{1,sizeof(a),a},{1,sizeof(b),b}}};
    AudioBufferList interleaved={1,{{2,sizeof(dst),dst}}};
    ToneQueueWrite(q,&planar);
    assert(ToneQueueRead(q,&interleaved,4)==4);
    for(int i=0;i<4;i++){assert(fabsf(dst[2*i]-a[i])<1e-6);assert(fabsf(dst[2*i+1]-b[i])<1e-6);}
    AudioBufferList bad={1,{{1,sizeof(a),a}}};
    ToneQueueWrite(q,&bad);assert(ToneQueueInvalid(q)==1);
    for(int i=0;i<10;i++)ToneQueueWrite(q,&input);
    assert(ToneQueueDropped(q)>0);
    ToneQueueDestroy(q);
    puts("PASS: FIFO stereo layout, priming, underrun, peak, invalid layout and bounded capacity");
    ToneWaveform *waveform = ToneWaveformCreate(2);
    assert(waveform);
    float bins[ToneWaveformBinCount];
    assert(ToneWaveformRead(waveform, bins) == 0);
    assert(bins[ToneWaveformBinCount - 1] == 0);
    ToneWaveformWrite(waveform, &input, 8);
    assert(ToneWaveformRead(waveform, bins) == 4);
    for (int i = 0; i < 4; ++i) {
        assert(fabsf(bins[ToneWaveformBinCount - 4 + i] - (2 * i + 1) / 10.0f) < 0.001f);
    }
    float negative[2] = {-0.25f, -0.5f};
    AudioBufferList mono = {1, {{1, sizeof(negative), negative}}};
    for (int i = 0; i < ToneWaveformBinCount + 2; ++i) ToneWaveformWrite(waveform, &mono, 2);
    assert(ToneWaveformRead(waveform, bins) == ToneWaveformBinCount + 6);
    for (int i = 0; i < ToneWaveformBinCount; ++i) assert(fabsf(bins[i] - 0.5f) < 0.001f);
    ToneWaveformDestroy(waveform);
    puts("PASS: waveform from stereo and mono PCM, bounded history, and silence");
    return 0;
}
