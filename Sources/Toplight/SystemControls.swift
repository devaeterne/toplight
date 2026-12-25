import AudioToolbox
import CoreAudio
import CoreWLAN
import Foundation
import IOKit.ps
import CoreGraphics

/// Default output device volume through public CoreAudio.
enum SystemVolume {
    private static func address(_ selector: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioDevicePropertyScopeOutput)
        -> AudioObjectPropertyAddress { .init(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain) }

    private static func read<T>(_ id: AudioObjectID, _ address: AudioObjectPropertyAddress, _ initial: T) -> T? {
        var address = address, value = initial, size = UInt32(MemoryLayout<T>.size)
        guard AudioObjectHasProperty(id, &address),
              AudioObjectGetPropertyData(id, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value
    }
    private static func write<T>(_ id: AudioObjectID, _ address: AudioObjectPropertyAddress, _ value: T) {
        var address = address, value = value
        AudioObjectSetPropertyData(id, &address, 0, nil, UInt32(MemoryLayout<T>.size), &value)
    }
    private static var device: AudioObjectID? {
        read(AudioObjectID(kAudioObjectSystemObject),
            address(kAudioHardwarePropertyDefaultOutputDevice, kAudioObjectPropertyScopeGlobal), AudioObjectID(0)).flatMap { $0 == 0 ? nil : $0 }
    }
    private static let volume = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
    private static let mute = address(kAudioDevicePropertyMute)

    /// nil when the output has no software volume, such as many HDMI displays.
    static var level: Double? {
        get {
            guard let device else { return nil }
            var a = volume, settable = DarwinBoolean(false)
            guard AudioObjectHasProperty(device, &a), AudioObjectIsPropertySettable(device, &a, &settable) == noErr,
                  settable.boolValue else { return nil }
            return read(device, volume, Float32(0)).map(Double.init)
        }
        set { if let device, let newValue { write(device, volume, Float32(min(max(newValue, 0), 1))) } }
    }
    static var isMuted: Bool {
        get { device.flatMap { read($0, mute, UInt32(0)) } == 1 }
        set { if let device { write(device, mute, UInt32(newValue ? 1 : 0)) } }
    }
}

/// Built-in display brightness. macOS has no public API for this, so a private framework is
/// loaded at run time; if it disappears in an update the slider is hidden and nothing else breaks.
enum SystemBrightness {
    private typealias Getter = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Setter = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private static let functions: (Getter, Setter)? = {
        guard let lib = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY),
              let get = dlsym(lib, "DisplayServicesGetBrightness"), let set = dlsym(lib, "DisplayServicesSetBrightness") else { return nil }
        return (unsafeBitCast(get, to: Getter.self), unsafeBitCast(set, to: Setter.self))
    }()
    private static var display: CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), count: UInt32 = 0
        guard CGGetActiveDisplayList(16, &ids, &count) == .success else { return nil }
        return ids.prefix(Int(count)).first { CGDisplayIsBuiltin($0) != 0 }
    }

    static var level: Double? {
        get {
            guard let functions, let display else { return nil }
            var value: Float = 0
            return functions.0(display, &value) == 0 ? Double(value) : nil
        }
        set { if let functions, let display, let newValue { _ = functions.1(display, Float(min(max(newValue, 0), 1))) } }
    }
}

struct Battery: Equatable, Sendable {
    let percent: Int
    let charging: Bool
    let pluggedIn: Bool

    static func read() -> Battery? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in list {
            guard let d = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let now = d[kIOPSCurrentCapacityKey] as? Int, let max = d[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
            return Battery(percent: now * 100 / max, charging: d[kIOPSIsChargingKey] as? Bool ?? false,
                           pluggedIn: d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue)
        }
        return nil
    }
}

/// The network name is left out on purpose: macOS only reveals it with Location permission.
enum WiFi: Equatable, Sendable {
    case off, searching, connected

    static func read() -> WiFi? {
        guard let interface = CWWiFiClient.shared().interface() else { return nil }
        if !interface.powerOn() { return .off }
        return interface.rssiValue() == 0 ? .searching : .connected
    }
    static func setPower(_ on: Bool) -> Bool {
        (try? CWWiFiClient.shared().interface()?.setPower(on)) != nil
    }
}
