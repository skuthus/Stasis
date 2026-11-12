import Foundation

/// Events go to a JSON-lines file in each process's own Documents (the app's and the widget's), pulled off
/// the phone with `devicectl device copy from --domain-type appDataContainer`.
enum SpikeLog {
    static var file: URL? {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.appending(path: "spike-log.jsonl")
    }

    static func write(_ event: String, _ detail: String = "") {
        guard let file else { return }
        let entry: [String: Any] = [
            "t": Date().timeIntervalSince1970, "event": event, "detail": detail,
            "process": ProcessInfo.processInfo.processName,
        ]
        guard var line = try? JSONSerialization.data(withJSONObject: entry, options: [.sortedKeys]) else { return }
        line.append(0x0A)
        if let handle = try? FileHandle(forWritingTo: file) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: line)
        } else {
            try? line.write(to: file)
        }
    }

    static func clear() {
        if let file { try? FileManager.default.removeItem(at: file) }
    }
}
