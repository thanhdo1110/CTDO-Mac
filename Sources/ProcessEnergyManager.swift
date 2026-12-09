import Foundation
import Combine
import AppKit

// MARK: - Process Energy & Thermal Monitor

public struct HeavyProcess: Identifiable, Equatable, Sendable {
    public var id: Int32 { pid }
    public let pid: Int32
    public let name: String
    public let cpu: Double
    public var isFrozen: Bool
}

@MainActor
public class ProcessEnergyManager: ObservableObject {
    public static let shared = ProcessEnergyManager()

    @Published public var processes: [HeavyProcess] = []
    @Published public var frozenPIDs: Set<Int32> = []
    @Published public var isScanning: Bool = false
    @Published public var statusMessage: String? = nil
    @Published public var lastRefreshed: Date = Date()

    private var frozenNames: [Int32: String] = [:]
    private var resumeWorkItems: [Int32: DispatchWorkItem] = [:]

    private let ignoredNames: Set<String> = [
        "kernel_task", "launchd", "WindowServer", "sysmond", "HyperMac", "CTDO",
        "Activity Monitor", "coreaudiod", "loginwindow", "fseventsd",
        "distnoted", "powerd", "opendirectoryd", "trustd", "UserEventAgent",
        "sandboxd", "diskarbitrationd", "mds", "mds_stores", "mdworker", "mdworker_shared",
        "notifyd", "cfprefsd", "logd", "symptomsd", "containermanagerd",
        "launchservicesd", "bluetoothd", "airportd", "coreduetd", "cloudd",
        "bird", "nsurlsessiond", "backupd", "thermald", "WindowManager",
        "Finder", "Dock", "SystemUIServer", "ControlCenter", "NotificationCenter", "Spotlight"
    ]

    private init() {}

    public func refreshProcesses() {
        guard !isScanning else { return }
        isScanning = true

        // Prune dead PIDs before scanning
        let liveFrozen = frozenPIDs.filter { pid in
            kill(pid, 0) == 0 || errno == EPERM
        }
        if liveFrozen != frozenPIDs {
            frozenPIDs = liveFrozen
            frozenNames = frozenNames.filter { liveFrozen.contains($0.key) }
        }

        let currentFrozen = self.frozenPIDs
        let savedFrozenNames = self.frozenNames
        let ignored = self.ignoredNames
        let myPID = ProcessInfo.processInfo.processIdentifier

        DispatchQueue.global(qos: .utility).async { [weak self] in
            // Single ps call fetches %cpu, pid, state, comm (eliminates pipe deadlock & 6 extra subprocesses!)
            let (text, code) = runProcess("/bin/ps", arguments: ["-Aceo", "%cpu,pid,state,comm", "-r"], timeout: 4.0)
            guard code == 0 else {
                DispatchQueue.main.async { self?.isScanning = false }
                return
            }

            var found: [HeavyProcess] = []
            var seenPIDs = Set<Int32>()

            for line in text.components(separatedBy: .newlines).dropFirst() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard !trimmed.isEmpty else { continue }
                let parts = trimmed.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true)
                guard parts.count == 4,
                      let cpu = Double(parts[0]),
                      let pid = Int32(parts[1]),
                      pid != myPID else { continue }

                let state = String(parts[2])
                let rawName = String(parts[3])
                let shortName = (rawName as NSString).lastPathComponent
                let isStopped = state.hasPrefix("T") || currentFrozen.contains(pid)

                guard !ignored.contains(shortName) && !ignored.contains(rawName) else { continue }
                // Only show active CPU consumers (>= 0.5%) or currently frozen processes so idle Macs show clean empty state.
                guard cpu >= 0.5 || isStopped else { continue }

                found.append(HeavyProcess(pid: pid, name: shortName, cpu: isStopped ? 0.0 : cpu, isFrozen: isStopped))
                seenPIDs.insert(pid)
                if found.count >= 6 { break }
            }

            // Ensure any frozen processes stay visible so the user never loses their Resume button!
            for pid in currentFrozen where !seenPIDs.contains(pid) {
                let name = savedFrozenNames[pid] ?? "PID \(pid)"
                found.insert(HeavyProcess(pid: pid, name: name, cpu: 0.0, isFrozen: true), at: 0)
            }

            DispatchQueue.main.async {
                guard let self else { return }
                self.processes = found
                self.isScanning = false
                self.lastRefreshed = Date()
            }
        }
    }

    // MARK: - Actions: Safe Freeze & Resume

    public func freezeProcess(pid: Int32, autoResumeAfter: TimeInterval? = 15.0) {
        statusMessage = nil

        // SAFETY GUARD: NEVER freeze the user's active frontmost application
        if let frontPID = NSWorkspace.shared.frontmostApplication?.processIdentifier, frontPID == pid {
            statusMessage = tr("Không đóng băng ứng dụng đang sử dụng trực tiếp.", "Cannot freeze the active frontmost application.")
            return
        }

        let res = kill(pid, SIGSTOP)
        if res != 0 {
            let err = errno
            statusMessage = err == EPERM
                ? tr("Không đủ quyền đóng băng tiến trình hệ thống này.", "Permission denied for this system process.")
                : tr("Tiến trình đã thoát hoặc không thể tạm dừng.", "Process already exited or could not be paused.")
            return
        }

        if let proc = processes.first(where: { $0.pid == pid }) {
            frozenNames[pid] = proc.name
        }
        frozenPIDs.insert(pid)
        updateLocalState(pid: pid, isFrozen: true)

        resumeWorkItems[pid]?.cancel()
        if let timeout = autoResumeAfter, timeout > 0 {
            let work = DispatchWorkItem { [weak self] in
                Task { @MainActor [weak self] in
                    if self?.frozenPIDs.contains(pid) == true {
                        self?.resumeProcess(pid: pid)
                    }
                }
            }
            resumeWorkItems[pid] = work
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout, execute: work)
        }
    }

    public func resumeProcess(pid: Int32) {
        resumeWorkItems[pid]?.cancel()
        resumeWorkItems.removeValue(forKey: pid)
        _ = kill(pid, SIGCONT)
        _ = setpriority(PRIO_PROCESS, id_t(pid), 0)
        frozenPIDs.remove(pid)
        frozenNames.removeValue(forKey: pid)
        statusMessage = nil
        updateLocalState(pid: pid, isFrozen: false)
    }

    /// Synchronously resume EVERY frozen process before app termination so no user app is ever left hung!
    public func resumeAllFrozenSync() {
        for (_, work) in resumeWorkItems { work.cancel() }
        resumeWorkItems.removeAll()
        for pid in frozenPIDs {
            _ = kill(pid, SIGCONT)
            _ = setpriority(PRIO_PROCESS, id_t(pid), 0)
        }
        frozenPIDs.removeAll()
        frozenNames.removeAll()
    }

    private func updateLocalState(pid: Int32, isFrozen: Bool) {
        if let idx = processes.firstIndex(where: { $0.pid == pid }) {
            let p = processes[idx]
            processes[idx] = HeavyProcess(pid: p.pid, name: p.name, cpu: isFrozen ? 0.0 : p.cpu, isFrozen: isFrozen)
        }
    }
}
