import Darwin
import Foundation

public struct ProcessList: Sendable {
    public init() {}

    public func runningNames() -> Set<String> {
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0]
        var size = 0
        guard sysctl(&mib, 4, nil, &size, nil, 0) == 0, size > 0 else { return [] }
        let count = size / MemoryLayout<kinfo_proc>.stride
        var procs = [kinfo_proc](repeating: kinfo_proc(), count: count + 16)
        size = procs.count * MemoryLayout<kinfo_proc>.stride
        guard sysctl(&mib, 4, &procs, &size, nil, 0) == 0 else { return [] }
        let n = size / MemoryLayout<kinfo_proc>.stride
        var names = Set<String>()
        for i in 0..<n {
            var comm = procs[i].kp_proc.p_comm
            let name = withUnsafePointer(to: &comm) { ptr in
                ptr.withMemoryRebound(to: CChar.self, capacity: Int(MAXCOMLEN) + 1) { String(cString: $0) }
            }
            if !name.isEmpty { names.insert(name) }
        }
        return names
    }

    // The kernel truncates p_comm to MAXCOMLEN (16) characters, so a long name only matches by prefix.
    public func isRunning(_ name: String) -> Bool {
        let names = runningNames()
        if names.contains(name) { return true }
        let truncated = String(name.prefix(Int(MAXCOMLEN)))
        return names.contains(truncated)
    }

    public func anyRunning(_ candidates: [String]) -> String? {
        candidates.first { isRunning($0) }
    }
}
