#if DEBUG || LABS_YES
import Foundation
import MetricKit

/// Keeps MetricKit's crash, hang and launch diagnostics as JSON files in Documents/Diagnostics, where Labs shares
/// them from. Nothing leaves the phone unless a tester shares a file.
///
/// `nonisolated`: MetricKit calls `didReceive` on a queue of its own. In this target classes default to the main
/// actor, and a main-actor witness called there traps at run time in every build.
nonisolated final class DiagnosticsRecorder: NSObject, MXMetricManagerSubscriber, Sendable {
    static let folderName = "Diagnostics"
    /// Files past this many, the oldest first, are deleted: a crash at every launch writes one a launch.
    static let kept = 30

    let folder: URL

    init(folder: URL = URL.documentsDirectory.appending(path: folderName)) {
        self.folder = folder
    }

    /// Writes what the system kept since the last launch, then what it delivers while the app runs.
    func start() {
        MXMetricManager.shared.add(self)
        record(MXMetricManager.shared.pastDiagnosticPayloads)
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) { record(payloads) }

    private func record(_ payloads: [MXDiagnosticPayload]) {
        for payload in payloads {
            save(payload.jsonRepresentation(), name: Self.fileName(payload))
        }
        prune()
    }

    func save(_ json: Data, name: String) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? json.write(to: folder.appending(path: name), options: .atomic)
    }

    /// The window's end and what it holds, such as `2026-12-06T05-20-01Z-crash.json`: the same payload delivered
    /// twice (once live, once as a past payload) overwrites itself.
    static func fileName(_ payload: MXDiagnosticPayload) -> String {
        var kinds: [String] = []
        if payload.crashDiagnostics?.isEmpty == false { kinds.append("crash") }
        if payload.hangDiagnostics?.isEmpty == false { kinds.append("hang") }
        if payload.appLaunchDiagnostics?.isEmpty == false { kinds.append("launch") }
        if payload.cpuExceptionDiagnostics?.isEmpty == false { kinds.append("cpu") }
        if payload.diskWriteExceptionDiagnostics?.isEmpty == false { kinds.append("disk") }
        return fileName(end: payload.timeStampEnd, kinds: kinds)
    }

    static func fileName(end: Date, kinds: [String]) -> String {
        let stamp = end.ISO8601Format().replacingOccurrences(of: ":", with: "-")
        return ([stamp] + (kinds.isEmpty ? ["other"] : kinds)).joined(separator: "-") + ".json"
    }

    /// Newest first: the names start with the window's end, which sorts as text.
    func files() -> [URL] {
        let found = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return found
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    private func prune() {
        for old in files().dropFirst(Self.kept) {
            try? FileManager.default.removeItem(at: old)
        }
    }
}
#endif
