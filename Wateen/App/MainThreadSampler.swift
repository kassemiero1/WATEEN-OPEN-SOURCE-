#if DEBUG && arch(arm64)
import Darwin
import Foundation
import ObjectiveC
import UIKit

/// Test builds only: records what the main thread is doing every millisecond, for the
/// CI "profile" job (macOS's own samplers could not read the simulator app's stacks).
/// Started by the launch environment WATEEN_PROFILE_DIR; stops when the test writes
/// `stop` there, then writes `stacks.txt` (raw addresses; CI turns them into names).
enum MainThreadSampler {
    private static let maxFrames = 256
    private static let clock = ContinuousClock()
    private static var t0 = ContinuousClock().now
    /// Main thread only: steps of the self-driven scroll, and frames that came late.
    static var marks: [(ms: UInt32, label: String)] = []
    static var lateFrames: [(ms: UInt32, duration: UInt32)] = []
    static var frameCount = 0
    static var dir: String?

    /// Milliseconds since the recording started.
    static func nowMs() -> UInt32 {
        let d = (clock.now - t0).components
        return UInt32(max(0, d.seconds * 1000 + d.attoseconds / 1_000_000_000_000_000))
    }
    static func mark(_ label: String) { marks.append((nowMs(), label)) }

    /// Call on the main thread at launch.
    static func startIfAsked() {
        guard let dir = ProcessInfo.processInfo.environment["WATEEN_PROFILE_DIR"], !dir.isEmpty else { return }
        let thread = mach_thread_self()
        let pthread = pthread_self()
        let top = UInt(bitPattern: pthread_get_stackaddr_np(pthread))
        let size = UInt(pthread_get_stacksize_np(pthread))
        let start = Date()
        t0 = clock.now
        self.dir = dir
        FrameWatch.shared.start()
        if ProcessInfo.processInfo.environment["WATEEN_PROFILE_AUTOSCROLL"] == "1" { AutoScroller.shared.start(after: 12) }
        let worker = Thread { run(thread: thread, low: top &- size, high: top, dir: dir, start: start) }
        worker.qualityOfService = .userInteractive
        worker.name = "wateen.sampler"
        worker.start()
    }

    private static func run(thread: thread_act_t, low: UInt, high: UInt, dir: String, start: Date) {
        let frames = UnsafeMutablePointer<UInt>.allocate(capacity: maxFrames)
        defer { frames.deallocate() }
        var stackIDs: [[UInt]: Int32] = [:]
        var stacks: [[UInt]] = []
        var samples: [(ms: UInt32, id: Int32)] = []
        samples.reserveCapacity(400_000)
        let stop = URL(fileURLWithPath: dir).appendingPathComponent("stop").path
        var lastCheck = Date()
        while true {
            // Nothing may allocate between suspend and resume: the main thread could hold the malloc lock.
            var count = 0
            if thread_suspend(thread) == KERN_SUCCESS {
                var state = arm_thread_state64_t()
                var n = mach_msg_type_number_t(MemoryLayout<arm_thread_state64_t>.size / MemoryLayout<natural_t>.size)
                let kr = withUnsafeMutablePointer(to: &state) {
                    $0.withMemoryRebound(to: natural_t.self, capacity: Int(n)) {
                        thread_get_state(thread, thread_state_flavor_t(ARM_THREAD_STATE64), $0, &n)
                    }
                }
                if kr == KERN_SUCCESS {
                    frames[0] = UInt(state.__pc); count = 1
                    var fp = UInt(state.__fp)
                    while count < maxFrames, fp >= low, fp &+ 16 <= high, fp % 8 == 0 {
                        let link = UnsafePointer<UInt>(bitPattern: fp)!
                        let ret = link[1]
                        if ret == 0 { break }
                        frames[count] = ret; count += 1
                        let next = link[0]
                        if next <= fp { break }
                        fp = next
                    }
                }
                thread_resume(thread)
            }
            if count > 0 {
                let stack = Array(UnsafeBufferPointer(start: frames, count: count))
                let id: Int32
                if let known = stackIDs[stack] { id = known } else {
                    id = Int32(stacks.count); stackIDs[stack] = id; stacks.append(stack)
                }
                samples.append((nowMs(), id))
            }
            if Date().timeIntervalSince(lastCheck) > 0.5 {
                lastCheck = Date()
                if FileManager.default.fileExists(atPath: stop) || Date().timeIntervalSince(start) > 600 { break }
            }
            usleep(1000)
        }
        write(stacks: stacks, samples: samples, dir: dir, start: start)
    }

    private static func write(stacks: [[UInt]], samples: [(ms: UInt32, id: Int32)], dir: String, start: Date) {
        var out = "WATEEN-STACKS 1\nSTART \(start.timeIntervalSince1970)\n"
        let (marks, late, frames) = DispatchQueue.main.sync { (Self.marks, Self.lateFrames, Self.frameCount) }
        out += "NOTE frames drawn: \(frames), late: \(late.count)\n"
        for m in marks { out += "M \(m.ms) \(m.label)\n" }
        for f in late { out += "F \(f.ms) \(f.duration)\n" }
        // Which translation lookups go through LocalizedLookupCache, and which exist.
        out += "NOTE text cache on: \(LocalizedLookupCache.active.joined(separator: " "))\n"
        var n: UInt32 = 0
        if let list = class_copyMethodList(Bundle.self, &n) {
            let names = (0..<Int(n)).map { NSStringFromSelector(method_getName(list[$0])) }
                .filter { $0.lowercased().contains("localiz") && $0.contains("ForKey") }
            free(list)
            out += "NOTE bundle lookups: \(names.sorted().joined(separator: " "))\n"
        }
        // Every address once: its image (path and load address) and the nearest exported name.
        var seen = Set<UInt>()
        for stack in stacks { for a in stack where seen.insert(a).inserted {
            var info = Dl_info()
            // A return address points after the call; look up the call itself.
            let lookup = a &- 1
            if dladdr(UnsafeRawPointer(bitPattern: lookup), &info) != 0 {
                let path = info.dli_fname.map { String(cString: $0) } ?? "?"
                let base = UInt(bitPattern: info.dli_fbase)
                let name = info.dli_sname.map { String(cString: $0) } ?? "?"
                out += "A \(String(a, radix: 16)) \(String(base, radix: 16)) \(path)\t\(name)\n"
            } else {
                out += "A \(String(a, radix: 16)) 0 ?\t?\n"
            }
        } }
        for (i, stack) in stacks.enumerated() {
            out += "S \(i) " + stack.map { String($0, radix: 16) }.joined(separator: " ") + "\n"
        }
        for s in samples { out += "T \(s.ms) \(s.id)\n" }
        let url = URL(fileURLWithPath: dir).appendingPathComponent("stacks.txt")
        try? out.write(to: url, atomically: true, encoding: .utf8)
    }
}

/// Counts frames and notes each one that came late (a stutter), with when it started.
final class FrameWatch: NSObject {
    static let shared = FrameWatch()
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0

    func start() {
        let l = CADisplayLink(target: self, selector: #selector(tick(_:)))
        l.add(to: .main, forMode: .common)
        link = l
    }

    @objc private func tick(_ l: CADisplayLink) {
        defer { last = l.timestamp }
        guard last > 0 else { return }
        MainThreadSampler.frameCount += 1
        let gap = l.timestamp - last
        let nominal = max(1.0 / 120, l.duration)
        if gap > nominal * 1.5 {
            let ms = UInt32(gap * 1000)
            let end = MainThreadSampler.nowMs()
            MainThreadSampler.lateFrames.append((end &- min(end, ms), ms))
        }
    }
}

/// Scrolls the page on screen by itself, like a person flicking up and down, so the
/// recording holds no test-tool work. Writes `stop` when done.
final class AutoScroller: NSObject {
    static let shared = AutoScroller()
    private var link: CADisplayLink?
    private weak var scroll: UIScrollView?
    private var step = 0
    private var stepStart: CFTimeInterval = 0
    private var last: CFTimeInterval = 0
    /// (label, points per second, seconds). Down the page is positive.
    private let plan: [(String, CGFloat, Double)] = [
        ("idle", 0, 4), ("down fast", 2400, 2.5), ("idle", 0, 1), ("up fast", -2400, 2.5), ("idle", 0, 1),
        ("down medium", 1200, 4), ("idle", 0, 1), ("up medium", -1200, 4), ("idle", 0, 1),
        ("down slow", 500, 8), ("idle", 0, 1), ("up slow", -500, 8), ("idle", 0, 1),
        ("down fast", 2400, 2.5), ("idle", 0, 1), ("up fast", -2400, 2.5), ("idle", 0, 2),
    ]

    func start(after seconds: Double) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { self.begin() }
    }

    private func begin() {
        scroll = Self.biggestScroll()
        MainThreadSampler.mark("scroll view: " + (scroll.map { "\(Int($0.contentSize.height)) pt" } ?? "none"))
        let l = CADisplayLink(target: self, selector: #selector(tick(_:)))
        l.add(to: .main, forMode: .common)
        link = l
    }

    @objc private func tick(_ l: CADisplayLink) {
        if stepStart == 0 { stepStart = l.timestamp; last = l.timestamp; MainThreadSampler.mark(plan[0].0) }
        let dt = l.timestamp - last
        last = l.timestamp
        if l.timestamp - stepStart >= plan[step].2 {
            step += 1
            stepStart = l.timestamp
            guard step < plan.count else {
                l.invalidate(); link = nil
                MainThreadSampler.mark("done")
                if let dir = MainThreadSampler.dir {
                    try? Data().write(to: URL(fileURLWithPath: dir).appendingPathComponent("stop"))
                }
                return
            }
            MainThreadSampler.mark(plan[step].0)
        }
        guard let s = scroll, plan[step].1 != 0 else { return }
        let top = -s.adjustedContentInset.top
        let bottom = max(top, s.contentSize.height - s.bounds.height + s.adjustedContentInset.bottom)
        let y = min(bottom, max(top, s.contentOffset.y + plan[step].1 * CGFloat(dt)))
        s.setContentOffset(CGPoint(x: s.contentOffset.x, y: y), animated: false)
    }

    /// The tallest scrolling page in the window (the tab on screen).
    private static func biggestScroll() -> UIScrollView? {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        var best: UIScrollView?
        func walk(_ v: UIView) {
            if let s = v as? UIScrollView, !s.isHidden, s.window != nil, s.alpha > 0.01,
               s.contentSize.height > s.bounds.height * 1.5,
               s.convert(s.bounds, to: nil).intersects(s.window!.bounds),
               s.contentSize.height > (best?.contentSize.height ?? 0) {
                best = s
            }
            v.subviews.forEach(walk)
        }
        windows.forEach(walk)
        return best
    }
}
#endif
