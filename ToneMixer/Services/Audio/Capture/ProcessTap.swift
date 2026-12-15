import Foundation
import CoreAudio
import AudioToolbox

/// Owns the tap resources. Captured processes are muted on their direct hardware route
/// until teardown; other apps' independent capture paths remain outside this control.
/// Always stop IO, destroy IOProc, then aggregate, then tap.
final class ProcessTap {
    private var tapID: AudioObjectID = 0
    private var aggregateID: AudioObjectID = 0
    private var ioProc: AudioDeviceIOProcID?
    private var running = false
    private let queue = DispatchQueue(label: "com.tonemixer.capture", qos: .userInteractive)

    func start(source: AudioSource, ownProcessID: AudioObjectID, output: AudioObjectID, sampleRate: Double, fifo: RealtimeFIFO) throws {
        stop()
        do {
            let description: CATapDescription
            if source.isDesktop {
                description = CATapDescription(stereoGlobalTapButExcludeProcesses: [ownProcessID])
            } else {
                let selected = source.processIDs.filter { $0 != ownProcessID }
                guard !selected.isEmpty else { throw AudioError(message: "Start audio in the selected app, then try again.") }
                description = CATapDescription(stereoMixdownOfProcesses: selected)
            }
            description.name = "ToneMixer capture"
            description.uuid = UUID()
            description.isPrivate = true
            description.muteBehavior = .muted
            description.isExclusive = source.isDesktop
            // Conference apps may replace their HAL process objects during a call.
            description.isProcessRestoreEnabled = !source.isDesktop
            try AudioError.check(AudioHardwareCreateProcessTap(description, &tapID), "Create process tap")
            let format = try HALProperties.read(tapID, kAudioTapPropertyFormat, initial: AudioStreamBasicDescription())
            guard format.mFormatID == kAudioFormatLinearPCM,
                  format.mFormatFlags & kAudioFormatFlagIsFloat != 0,
                  format.mBitsPerChannel == 32, format.mChannelsPerFrame == 2,
                  abs(format.mSampleRate - sampleRate) < 1 else {
                throw AudioError(message: "This output format is not supported by the first stereo prototype. Try built-in speakers or wired stereo headphones.")
            }
            let uid = try HALProperties.string(output, kAudioDevicePropertyDeviceUID)
            let config: [String: Any] = [
                kAudioAggregateDeviceNameKey: "ToneMixer Private Tap",
                kAudioAggregateDeviceUIDKey: UUID().uuidString,
                kAudioAggregateDeviceMainSubDeviceKey: uid,
                kAudioAggregateDeviceIsPrivateKey: true,
                kAudioAggregateDeviceIsStackedKey: false,
                kAudioAggregateDeviceTapAutoStartKey: true,
                kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: uid]],
                kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]]
            ]
            try AudioError.check(AudioHardwareCreateAggregateDevice(config as CFDictionary, &aggregateID), "Create private aggregate")
            try AudioError.check(AudioDeviceCreateIOProcIDWithBlock(&ioProc, aggregateID, queue, fifo.captureBlock()), "Install capture callback")
            try AudioError.check(AudioDeviceStart(aggregateID, ioProc), "Start capture (check System Audio Recording permission)")
            running = true
        } catch { stop(); throw error }
    }
    func stop() {
        if aggregateID != 0 {
            if let ioProc {
                if running { _ = AudioDeviceStop(aggregateID, ioProc) }
                _ = AudioDeviceDestroyIOProcID(aggregateID, ioProc)
            }
            _ = AudioHardwareDestroyAggregateDevice(aggregateID)
        }
        ioProc = nil; aggregateID = 0; running = false
        if tapID != 0 { _ = AudioHardwareDestroyProcessTap(tapID); tapID = 0 }
    }
    deinit { stop() }
}
