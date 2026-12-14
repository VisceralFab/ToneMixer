import Foundation
import CoreAudio
import AudioToolbox

/// Core Audio property access: only the typed values used by this project.
enum HALProperties {
    static let system = AudioObjectID(kAudioObjectSystemObject)
    static func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        .init(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }
    static func read<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, initial: T) throws -> T {
        var addr = address(selector)
        var value = initial
        var size = UInt32(MemoryLayout<T>.size)
        let status = withUnsafeMutableBytes(of: &value) { bytes in
            AudioObjectGetPropertyData(object, &addr, 0, nil, &size, bytes.baseAddress!)
        }
        try AudioError.check(status, "Read audio property \(selector)")
        return value
    }
    static func processList() throws -> [AudioObjectID] {
        var addr = address(kAudioHardwarePropertyProcessObjectList)
        var size: UInt32 = 0
        try AudioError.check(AudioObjectGetPropertyDataSize(system, &addr, 0, nil, &size), "List audio processes")
        guard size > 0 else { return [] }
        var values = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        let status = values.withUnsafeMutableBytes { bytes in
            AudioObjectGetPropertyData(system, &addr, 0, nil, &size, bytes.baseAddress!)
        }
        try AudioError.check(status, "Read audio processes")
        return Array(values.prefix(Int(size) / MemoryLayout<AudioObjectID>.size))
    }
    static func processObject(pid: pid_t) throws -> AudioObjectID {
        var addr = address(kAudioHardwarePropertyTranslatePIDToProcessObject)
        var input = pid
        var output: AudioObjectID = 0
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(system, &addr, UInt32(MemoryLayout<pid_t>.size), &input, &size, &output)
        try AudioError.check(status, "Resolve process \(pid)")
        guard output != 0 else { throw AudioError(message: "Audio process is not registered yet.") }
        return output
    }
    static func string(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) throws -> String {
        var addr = address(selector)
        var result: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        try AudioError.check(AudioObjectGetPropertyData(object, &addr, 0, nil, &size, &result), "Read audio string")
        // HAL CF properties return an owned reference.
        guard let result else { return "" }
        return result.takeRetainedValue() as String
    }
    static func defaultOutput() throws -> AudioObjectID {
        let id = try read(system, kAudioHardwarePropertyDefaultOutputDevice, initial: AudioObjectID(0))
        guard id != 0 else { throw AudioError(message: "No default audio output device.") }
        return id
    }
}
