import Foundation
import UIKit

/// 越狱环境屏幕事件注入。
/// 主路径：IOHIDEventSystemClient（iOS 14+，越狱/巨魔下可私用）
/// 备选：SimulateTouch 的 STEvent / 命令行 simulatetouch
enum UIInjection {

    static var isJailbroken: Bool {
        let paths = ["/var/jb", "/usr/sbin/sshd", "/bin/bash", "/usr/bin/ssh",
                     "/Applications/Cydia.app", "/private/var/lib/apt"]
        return paths.contains { FileManager.default.fileExists(atPath: $0) }
        || FileManager.default.isWritableFile(atPath: "/private/var/mobile")
    }

    static func tap(x: Int, y: Int) -> String {
        if let r = IOHIDInject.tap(x: Double(x), y: Double(y)) { return r }
        if let r = SimulateTouchInject.tap(x: Double(x), y: Double(y)) { return r }
        return "注入失败：当前环境不支持（非越狱或私有 API 不可用）"
    }

    static func swipe(x1: Int, y1: Int, x2: Int, y2: Int, durationMs: Int = 300) -> String {
        if let r = IOHIDInject.swipe(x1: Double(x1), y1: Double(y1),
                                     x2: Double(x2), y2: Double(y2), ms: durationMs) { return r }
        if let r = SimulateTouchInject.swipe(x1: Double(x1), y1: Double(y1),
                                             x2: Double(x2), y2: Double(y2), ms: durationMs) { return r }
        return "注入失败：当前环境不支持"
    }

    static func pressHome() -> String {
        if let r = IOHIDInject.homeButton() { return r }
        let r = SimulateTouchInject.key("HOME")
        return r ?? "press_home 不支持"
    }

    static func doubleTap(x: Int, y: Int) -> String {
        _ = tap(x: x, y: y)
        Thread.sleep(forTimeInterval: 0.08)
        return tap(x: x, y: y)
    }
}

// MARK: - IOHIDEventSystemClient
private enum IOHIDInject {
    typealias CreateT = @convention(c) (CFString, UInt64) -> UnsafeMutableRawPointer?
    typealias DispatchT = @convention(c) (UnsafeMutableRawPointer, UnsafeMutableRawPointer) -> Void
    typealias MakeEventT = @convention(c) (UInt32, UInt64, Double) -> UnsafeMutableRawPointer?
    typealias SetIntT = @convention(c) (UnsafeMutableRawPointer, UInt32, Int64) -> Void
    typealias SetDoubleT = @convention(c) (UnsafeMutableRawPointer, UInt32, Double) -> Void

    static let handle: UnsafeMutableRawPointer? = {
        guard let h = dlopen("/usr/lib/libIOHIDEventSystemClient.dylib", RTLD_NOW)
            ?? dlopen("/System/Library/PrivateFrameworks/IOKit.framework/IOKit", RTLD_NOW)
        else { return nil }
        guard let createP = dlsym(h, "IOHIDEventSystemClientCreate") else { return nil }
        let create = unsafeBitCast(createP, to: CreateT.self)
        return create("com.apple.iohid.default" as CFString, 0)
    }()

    static func tap(x: Double, y: Double) -> String? {
        guard let client = handle else { return nil }
        guard let h = dlopen("/usr/lib/libIOHIDEventSystemClient.dylib", RTLD_NOW)
            ?? dlopen("/System/Library/PrivateFrameworks/IOKit.framework/IOKit", RTLD_NOW),
              let mkP = dlsym(h, "IOHIDEventCreateDigitizerEvent"),
              let dispatchP = dlsym(h, "IOHIDEventSystemClientDispatchEvent"),
              let setIntP = dlsym(h, "IOHIDEventSetIntegerValue"),
              let setDblP = dlsym(h, "IOHIDEventSetDoubleValue")
        else { return nil }
        let mk = unsafeBitCast(mkP, to: MakeEventT.self)
        let dispatch = unsafeBitCast(dispatchP, to: DispatchT.self)
        let setInt = unsafeBitCast(setIntP, to: SetIntT.self)
        let setDbl = unsafeBitCast(setDblP, to: SetDoubleT.self)

        // 4 = kIOHIDEventTypeDigitizer
        guard let ev = mk(4, 0, 0) else { return nil }
        setInt(ev, 0, 0)                 // 0 = kIOHIDDigitizerTransducerTypeFinger
        setInt(ev, 1, 1)                 // 1 = kIOHIDEventFieldDigitizerIsDisplayIntegrated
        setInt(ev, 5, 1)                 // 5 = kIOHIDEventFieldDigitizerRange
        setInt(ev, 6, 1)                 // 6 = kIOHIDEventFieldDigitizerTouch
        setDbl(ev, 2, x)
        setDbl(ev, 3, y)
        setInt(ev, 7, 1)                 // 7 = kIOHIDEventFieldDigitizerEventMask
        setInt(ev, 9, 1)                 // 9 = kIOHIDEventFieldDigitizerIndex
        dispatch(client, ev)

        Thread.sleep(forTimeInterval: 0.06)
        setInt(ev, 6, 0)                 // touch = 0 → release
        dispatch(client, ev)
        return "tap 注入成功 (\(Int(x)), \(Int(y)))"
    }

    static func swipe(x1: Double, y1: Double, x2: Double, y2: Double, ms: Int) -> String? { nil }
    static func homeButton() -> String? { nil }
}

// MARK: - SimulateTouch / 命令行
private enum SimulateTouchInject {
    static func tap(x: Double, y: Double) -> String? {
        let r = run("/var/jb/usr/bin/simulatetouch", ["-t", "\(Int(x))", "\(Int(y))"])
        return r.isEmpty ? nil : r
    }
    static func swipe(x1: Double, y1: Double, x2: Double, y2: Double, ms: Int) -> String? {
        let r = run("/var/jb/usr/bin/simulatetouch",
                    ["-m", "\(Int(x1))", "\(Int(y1))", "-M", "\(Int(x2))", "\(Int(y2))"])
        return r.isEmpty ? nil : r
    }
    static func key(_ k: String) -> String? {
        let r = run("/var/jb/usr/bin/simulatetouch", ["-k", k])
        return r.isEmpty ? nil : r
    }
    private static func run(_ path: String, _ args: [String]) -> String {
        guard FileManager.default.isExecutableFile(atPath: path) else { return "" }
        let p = Process(); p.executableURL = URL(fileURLWithPath: path); p.arguments = args
        let pipe = Pipe(); p.standardOutput = pipe; p.standardError = pipe
        do { try p.run(); p.waitUntilExit() } catch { return "" }
        let d = pipe.fileHandleForReading.readDataToEndOfFile()
        return String(data: d, encoding: .utf8) ?? ""
    }
}
