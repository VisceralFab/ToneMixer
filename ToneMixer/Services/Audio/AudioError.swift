import Foundation
import CoreAudio
import AudioToolbox

struct AudioError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
    static func check(_ status: OSStatus, _ operation: String) throws {
        guard status == noErr else { throw AudioError(message: "\(operation) failed (OSStatus \(status)).") }
    }
}
