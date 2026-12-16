import Foundation
import AppKit

struct ProcInfo: Identifiable {
    let id: Int32
    let name: String
    let cpu: Double
    let mem: Int64
}

struct BatteryInfo {
    var percent = 0
    var cycles = 0
    var health = 0
}

final class SystemStats: ObservableObject {
    @Published var cpu: Double = 0
    @Published var memUsed: Int64 = 0
    @Published var memTotal: Int64 = Int64(ProcessInfo.processInfo.physicalMemory)
    @Published var diskFree: Int64 = 0
    @Published var diskTotal: Int64 = 0
    @Published var top: [ProcInfo] = []
    @Published var battery: BatteryInfo?
    var detailed = false

    private var timer: Timer?
    private var lastTicks: (UInt64, UInt64) = (0, 0)
    private var tick = 0

    init() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in self?.refresh() }
    }

    var diskUsedRatio: Double { diskTotal > 0 ? Double(diskTotal - diskFree) / Double(diskTotal) : 0 }
    var memRatio: Double { memTotal > 0 ? Double(memUsed) / Double(memTotal) : 0 }
    var uptime: String {
        let s = Int(ProcessInfo.processInfo.systemUptime)
        return s >= 86400 ? "\(s / 86400) j \(s % 86400 / 3600) h" : "\(s / 3600) h \(s % 3600 / 60) min"
    }

    func refresh() {
        cpu = readCPU()
        memUsed = readMem()
        if let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]) {
            diskFree = v.volumeAvailableCapacityForImportantUsage ?? 0
            diskTotal = Int64(v.volumeTotalCapacity ?? 0)
        }
        tick += 1
        guard detailed || tick == 1 else { return }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let procs = Self.readTop()
            let bat = Self.readBattery()
            DispatchQueue.main.async { self?.top = procs; self?.battery = bat }
        }
    }

    private func readCPU() -> Double {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard kr == KERN_SUCCESS else { return 0 }
        let busy = UInt64(info.cpu_ticks.0) + UInt64(info.cpu_ticks.1) + UInt64(info.cpu_ticks.3)
        let all = busy + UInt64(info.cpu_ticks.2)
        defer { lastTicks = (busy, all) }
        let db = busy &- lastTicks.0, da = all &- lastTicks.1
        return lastTicks.1 == 0 || da == 0 ? 0 : Double(db) / Double(da)
    }

    private func readMem() -> Int64 {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count) }
        }
        guard kr == KERN_SUCCESS else { return 0 }
        let page = Int64(sysconf(_SC_PAGESIZE))
        return (Int64(stats.active_count) + Int64(stats.wire_count) + Int64(stats.compressor_page_count)) * page
    }

    private static func readTop() -> [ProcInfo] {
        let out = Shell.run("/bin/ps", ["-Aceo", "pid=,pcpu=,rss=,comm=", "-r"], timeout: 5).out
        return out.split(separator: "\n").prefix(12).compactMap { line in
            let p = line.split(separator: " ", maxSplits: 3, omittingEmptySubsequences: true)
            guard p.count == 4, let pid = Int32(p[0]), let cpu = Double(p[1].replacingOccurrences(of: ",", with: ".")), let rss = Int64(p[2]) else { return nil }
            return ProcInfo(id: pid, name: String(p[3]), cpu: cpu, mem: rss * 1024)
        }
    }

    private static func readBattery() -> BatteryInfo? {
        let out = Shell.run("/usr/sbin/ioreg", ["-rn", "AppleSmartBattery"], timeout: 5).out
        func val(_ key: String) -> Int? {
            guard let r = out.range(of: "\"\(key)\" = (\\d+)", options: .regularExpression) else { return nil }
            return Int(out[r].split(separator: " ").last ?? "")
        }
        guard let cycles = val("CycleCount"), let design = val("DesignCapacity"), design > 0 else { return nil }
        let raw = val("AppleRawMaxCapacity") ?? design
        return BatteryInfo(percent: val("CurrentCapacity") ?? 0, cycles: cycles, health: min(100, raw * 100 / design))
    }
}
