import Foundation
import CoreGraphics
import IOKit

// MARK: - Dynamic SkyLight Private Framework Bindings

public typealias SLSConfigureDisplayEnabledFunc = @convention(c) (CGDisplayConfigRef?, CGDirectDisplayID, Bool) -> CGError
public typealias SLSGetDisplayListFunc = @convention(c) (UInt32, UnsafeMutablePointer<CGDirectDisplayID>?, UnsafeMutablePointer<UInt32>?) -> CGError

private let skyLightHandle: UnsafeMutableRawPointer? = {
    dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_NOW)
}()

private let slsConfigureDisplayEnabledFn: SLSConfigureDisplayEnabledFunc? = {
    guard let handle = skyLightHandle, let sym = dlsym(handle, "SLSConfigureDisplayEnabled") else {
        return nil
    }
    return unsafeBitCast(sym, to: SLSConfigureDisplayEnabledFunc.self)
}()

private let slsGetDisplayListFn: SLSGetDisplayListFunc? = {
    guard let handle = skyLightHandle, let sym = dlsym(handle, "SLSGetDisplayList") else {
        return nil
    }
    return unsafeBitCast(sym, to: SLSGetDisplayListFunc.self)
}()

public func SLSConfigureDisplayEnabled(_ config: CGDisplayConfigRef?, _ display: CGDirectDisplayID, _ enabled: Bool) -> CGError {
    if let fn = slsConfigureDisplayEnabledFn {
        return fn(config, display, enabled)
    }
    return .failure
}

public func SLSGetDisplayList(_ maxDisplays: UInt32, _ displays: UnsafeMutablePointer<CGDirectDisplayID>?, _ count: UnsafeMutablePointer<UInt32>?) -> CGError {
    if let fn = slsGetDisplayListFn {
        return fn(maxDisplays, displays, count)
    }
    return CGGetOnlineDisplayList(maxDisplays, displays, count)
}

// MARK: - IOKit display name lookups
public let kIODisplayOnlyPreferredName: UInt32 = 0x00000200
public let kDisplayVendorIDKey = "DisplayVendorID"
public let kDisplayProductIDKey = "DisplayProductID"
public let kDisplayProductNameKey = "DisplayProductName"

@_silgen_name("IODisplayCreateInfoDictionary")
public func IODisplayCreateInfoDictionary(
    _ service: io_service_t,
    _ options: UInt32
) -> Unmanaged<CFDictionary>?

// MARK: - Shared In-Process AppleSMC Reader (Zero Subprocess, Zero Sudo)

/// Đọc trực tiếp khóa AppleSMC qua IOKit trong tiến trình (0 tiến trình con, không cần root).
/// Dùng lại duy nhất một kết nối `io_connect_t` an toàn đa luồng cho BatteryManager, ThermalManager, FanManager.
public final class AppleSMCClient: @unchecked Sendable {
    public static let shared = AppleSMCClient()

    private var conn: io_connect_t = 0
    private let lock = NSLock()
    /// Cache key info (size + type) để giảm một nửa số lần gọi kernel IOKit ở mỗi lần đọc định kỳ.
    private var keyInfoCache: [UInt32: (size: UInt32, type: UInt32)] = [:]
    private var missingKeys: Set<UInt32> = []

    public static let typeFloat = fourCC("flt ")
    public static let typeSP78  = fourCC("sp78")
    public static let typeFPE2  = fourCC("fpe2")
    public static let typeUI8   = fourCC("ui8 ")
    public static let typeUI16  = fourCC("ui16")
    public static let typeUI32  = fourCC("ui32")

    public init() {
        openIfNeeded()
    }

    deinit {
        lock.lock()
        if conn != 0 {
            IOServiceClose(conn)
            conn = 0
        }
        lock.unlock()
    }

    private func openIfNeeded() {
        guard conn == 0 else { return }
        let svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard svc != 0 else { return }
        if IOServiceOpen(svc, mach_task_self_, 0, &conn) != KERN_SUCCESS {
            conn = 0
        }
        IOObjectRelease(svc)
    }

    public static func fourCC(_ s: String) -> UInt32 {
        s.utf8.reduce(0) { ($0 << 8) | UInt32($1) }
    }

    private static func u32(_ b: [UInt8], _ offset: Int) -> UInt32 {
        b[offset..<(offset + 4)].withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
    }

    /// Chỉ mở lại kết nối khi kênh IOKit thực sự đứt; không đóng/mở lại khi key bị từ chối quyền (e00002c1) hoặc không tồn tại.
    private static func isConnectionLost(_ kr: kern_return_t) -> Bool {
        kr == kIOReturnNotOpen
            || kr == kIOReturnIPCError
            || kr == kIOReturnNoDevice
            || kr == MACH_SEND_INVALID_DEST
            || kr == MACH_SEND_INVALID_RIGHT
    }

    private func call(cmd: UInt8, key: UInt32 = 0, index: UInt32 = 0, size: UInt32 = 0) -> [UInt8]? {
        openIfNeeded()
        guard conn != 0 else { return nil }
        var inp = [UInt8](repeating: 0, count: 80)
        withUnsafeBytes(of: key) { inp.replaceSubrange(0..<4, with: $0) }
        withUnsafeBytes(of: size) { inp.replaceSubrange(28..<32, with: $0) }
        inp[42] = cmd
        withUnsafeBytes(of: index) { inp.replaceSubrange(44..<48, with: $0) }
        var out = [UInt8](repeating: 0, count: 80)
        var outSize = 80
        var kr = IOConnectCallStructMethod(conn, 2, inp, 80, &out, &outSize)
        if kr != KERN_SUCCESS && Self.isConnectionLost(kr) {
            IOServiceClose(conn)
            conn = 0
            openIfNeeded()
            guard conn != 0 else { return nil }
            outSize = 80
            kr = IOConnectCallStructMethod(conn, 2, inp, 80, &out, &outSize)
        }
        return kr == KERN_SUCCESS && out[40] == 0 ? out : nil
    }

    private func cachedKeyInfo(code: UInt32) -> (size: UInt32, type: UInt32)? {
        if let cached = keyInfoCache[code] { return cached }
        if missingKeys.contains(code) { return nil }
        guard let info = call(cmd: 9, key: code) else {
            // Only cache missing if connection is alive
            if conn != 0 { missingKeys.insert(code) }
            return nil
        }
        let sz = Self.u32(info, 28)
        let tp = Self.u32(info, 32)
        guard sz > 0 && sz <= 32 else {
            missingKeys.insert(code)
            return nil
        }
        let entry = (size: sz, type: tp)
        keyInfoCache[code] = entry
        return entry
    }

    /// Đọc mảng byte thô + kiểu dữ liệu 4CC của khóa SMC.
    public func readKeyWithType(_ keyName: String) -> (type: UInt32, bytes: [UInt8])? {
        lock.lock()
        defer { lock.unlock() }
        let code = Self.fourCC(keyName)
        guard let info = cachedKeyInfo(code: code),
              let val = call(cmd: 5, key: code, size: info.size) else {
            return nil
        }
        return (info.type, Array(val[48..<(48 + Int(info.size))]))
    }

    /// Đọc mảng byte thô của khóa SMC (trả `nil` nếu khóa không tồn tại trên dòng máy này).
    public func readKeyBytes(_ keyName: String) -> [UInt8]? {
        readKeyWithType(keyName)?.bytes
    }

    /// Đọc giá trị số (hỗ trợ cả Apple Silicon `flt `/`ui*` lẫn Intel `sp78`/`fpe2`).
    public func readNumber(_ keyName: String) -> Double? {
        guard let (type, bytes) = readKeyWithType(keyName) else { return nil }
        return Self.decodeNumber(type: type, bytes: bytes)
    }

    public static func decodeNumber(type: UInt32, bytes: [UInt8]) -> Double? {
        switch type {
        case typeFloat:
            guard bytes.count >= 4 else { return nil }
            let bits = bytes.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
            let val = Double(Float(bitPattern: bits))
            return val.isFinite ? val : nil
        case typeSP78:
            guard bytes.count >= 2 else { return nil }
            let raw = Int16(bitPattern: (UInt16(bytes[0]) << 8) | UInt16(bytes[1]))
            return Double(raw) / 256.0
        case typeFPE2:
            guard bytes.count >= 2 else { return nil }
            let raw = (UInt16(bytes[0]) << 8) | UInt16(bytes[1])
            return Double(raw) / 4.0
        case typeUI8:
            guard bytes.count >= 1 else { return nil }
            return Double(bytes[0])
        case typeUI16:
            guard bytes.count >= 2 else { return nil }
            return Double((UInt16(bytes[0]) << 8) | UInt16(bytes[1]))
        case typeUI32:
            guard bytes.count >= 4 else { return nil }
            let raw = (UInt32(bytes[0]) << 24) | (UInt32(bytes[1]) << 16) | (UInt32(bytes[2]) << 8) | UInt32(bytes[3])
            return Double(raw)
        default:
            if bytes.count == 4 {
                let bits = bytes.withUnsafeBytes { $0.loadUnaligned(as: UInt32.self) }
                let val = Double(Float(bitPattern: bits))
                if val.isFinite { return val }
            }
            return nil
        }
    }

    /// Tổng số khóa SMC (dùng cho tự động khám phá cảm biến nhiệt).
    public func keyCount() -> UInt32? {
        guard let bytes = readKeyBytes("#KEY"), bytes.count >= 4 else { return nil }
        return (UInt32(bytes[0]) << 24) | (UInt32(bytes[1]) << 16) | (UInt32(bytes[2]) << 8) | UInt32(bytes[3])
    }

    /// Đọc tên khóa 4 ký tự tại chỉ số `index`.
    public func keyName(at index: UInt32) -> String? {
        lock.lock()
        defer { lock.unlock() }
        guard let k = call(cmd: 8, index: index) else { return nil }
        let code = Self.u32(k, 0)
        let chars = [
            UInt8((code >> 24) & 0xFF),
            UInt8((code >> 16) & 0xFF),
            UInt8((code >> 8) & 0xFF),
            UInt8(code & 0xFF),
        ]
        guard chars.allSatisfy({ $0 >= 0x20 && $0 <= 0x7E }) else { return nil }
        return String(bytes: chars, encoding: .ascii)
    }

    /// Xóa cache key lỗi (ví dụ sau wake nếu cần dò lại).
    public func resetCache() {
        lock.lock()
        missingKeys.removeAll()
        lock.unlock()
    }
}
