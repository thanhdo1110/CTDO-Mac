import Foundation
import AppKit

// MARK: - Bluetooth Manager (Native IOBluetooth Dynamic Bridge)

public final class BluetoothManager: @unchecked Sendable {
    public static let shared = BluetoothManager()

    private typealias GetPowerStateFunc = @convention(c) () -> Int32
    private typealias SetPowerStateFunc = @convention(c) (Int32) -> Void

    private let lock = NSLock()
    private var getPowerState: GetPowerStateFunc?
    private var setPowerState: SetPowerStateFunc?
    private var isLoaded: Bool = false

    private init() {
        loadFramework()
    }

    private func loadFramework() {
        guard let handle = dlopen("/System/Library/Frameworks/IOBluetooth.framework/IOBluetooth", RTLD_LAZY) else {
            return
        }
        if let symGet = dlsym(handle, "IOBluetoothPreferenceGetControllerPowerState") {
            getPowerState = unsafeBitCast(symGet, to: GetPowerStateFunc.self)
        }
        if let symSet = dlsym(handle, "IOBluetoothPreferenceSetControllerPowerState") {
            setPowerState = unsafeBitCast(symSet, to: SetPowerStateFunc.self)
        }
        isLoaded = (getPowerState != nil && setPowerState != nil)
    }

    public var isAvailable: Bool {
        guard isLoaded else { return false }
        // Crucial TCC privacy guard: Never call IOBluetooth if the bundle lacks NSBluetoothAlwaysUsageDescription!
        guard Bundle.main.object(forInfoDictionaryKey: "NSBluetoothAlwaysUsageDescription") != nil else {
            return false
        }
        return true
    }

    public var isPowerOn: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            guard isAvailable, let getPower = getPowerState else { return true }
            return getPower() != 0
        }
        set {
            _ = setPower(newValue)
        }
    }

    @discardableResult
    public func setPower(_ on: Bool) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard isAvailable, let setPowerFn = setPowerState else { return false }
        setPowerFn(on ? 1 : 0)
        return true
    }
}
