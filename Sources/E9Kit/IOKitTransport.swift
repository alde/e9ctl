import Foundation
import IOKit.hid

/// Talks to the E9's configuration interface through IOHIDManager.
///
/// The mouse exposes two USB interfaces; only the keyboard-class one carries
/// the vendor feature reports. macOS treats it as a keyboard, so the calling
/// process needs Input Monitoring permission.
public final class IOKitTransport: HIDTransport {
    public static let vendorID = 0x04F3
    /// 0x026E is the wired connection, 0x026F the 2.4G dongle (per the vendor's web driver).
    public static let productIDs = [0x026E, 0x026F]
    /// Large enough for the biggest input report (31 bytes + report ID) with headroom.
    private static let inputBufferSize = 64

    private let manager: IOHIDManager
    private let device: IOHIDDevice
    private let inputBuffer: UnsafeMutablePointer<UInt8>
    private var pendingInputReports: [(id: UInt8, bytes: [UInt8])] = []

    public let productID: Int

    /// True when connected through the 2.4G dongle rather than the cable.
    public var isWireless: Bool { productID == 0x026F }

    public init() throws {
        manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matches = Self.productIDs.map {
            [kIOHIDVendorIDKey: Self.vendorID, kIOHIDProductIDKey: $0] as CFDictionary
        }
        IOHIDManagerSetDeviceMatchingMultiple(manager, matches as CFArray)
        try Self.check(IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone)), "Open HID manager")
        device = try Self.configInterface(of: manager)
        productID = Self.intProperty(device, kIOHIDProductIDKey)
        inputBuffer = .allocate(capacity: Self.inputBufferSize)
        registerInputCallback()
    }

    deinit {
        IOHIDDeviceUnscheduleFromRunLoop(device, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
        IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        inputBuffer.deallocate()
    }

    public func sendFeatureReport(id: UInt8, payload: [UInt8]) throws {
        // IOKit expects the report ID as the first byte when the device uses numbered reports.
        let report = [id] + payload
        let result = report.withUnsafeBufferPointer {
            IOHIDDeviceSetReport(device, kIOHIDReportTypeFeature, CFIndex(id), $0.baseAddress!, $0.count)
        }
        try Self.check(result, "SET_REPORT feature 0x\(String(id, radix: 16))")
    }

    public func receiveFeatureReport(id: UInt8, length: Int) throws -> [UInt8] {
        var buffer = [UInt8](repeating: 0, count: length + 1)
        var size = CFIndex(buffer.count)
        let result = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, CFIndex(id), &buffer, &size)
        try Self.check(result, "GET_REPORT feature 0x\(String(id, radix: 16))")
        // Strip the leading report ID so callers index the payload as WebHID does.
        let report = Array(buffer.prefix(size))
        return report.first == id ? Array(report.dropFirst()) : report
    }

    public func nextInputReport(id: UInt8, timeout: Double) throws -> [UInt8]? {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let index = pendingInputReports.firstIndex(where: { $0.id == id }) {
                return pendingInputReports.remove(at: index).bytes
            }
            CFRunLoopRunInMode(.defaultMode, deadline.timeIntervalSinceNow, true)
        }
        return nil
    }

    fileprivate func receivedInput(id: UInt8, bytes: [UInt8]) {
        pendingInputReports.append((id, bytes))
    }

    private func registerInputCallback() {
        let context = Unmanaged.passUnretained(self).toOpaque()
        IOHIDDeviceRegisterInputReportCallback(
            device, inputBuffer, Self.inputBufferSize, inputReportCallback, context)
        IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetCurrent(), CFRunLoopMode.defaultMode.rawValue)
    }

    /// Picks the interface with feature reports; the plain mouse interface has none.
    private static func configInterface(of manager: IOHIDManager) throws -> IOHIDDevice {
        let devices = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>) ?? []
        guard let device = devices.max(by: {
            intProperty($0, kIOHIDMaxFeatureReportSizeKey) < intProperty($1, kIOHIDMaxFeatureReportSizeKey)
        }), intProperty(device, kIOHIDMaxFeatureReportSizeKey) > 0 else {
            throw TransportError.deviceNotFound
        }
        return device
    }

    private static func intProperty(_ device: IOHIDDevice, _ key: String) -> Int {
        (IOHIDDeviceGetProperty(device, key as CFString) as? Int) ?? 0
    }

    private static func check(_ result: IOReturn, _ operation: String) throws {
        switch result {
        case kIOReturnSuccess: return
        case kIOReturnNotPermitted: throw TransportError.notPermitted
        default: throw TransportError.ioFailure(operation: operation, code: result)
        }
    }
}

private func inputReportCallback(
    context: UnsafeMutableRawPointer?, result: IOReturn, sender: UnsafeMutableRawPointer?,
    type: IOHIDReportType, reportID: UInt32, report: UnsafeMutablePointer<UInt8>, length: CFIndex
) {
    guard let context, result == kIOReturnSuccess else { return }
    let transport = Unmanaged<IOKitTransport>.fromOpaque(context).takeUnretainedValue()
    var bytes = Array(UnsafeBufferPointer(start: report, count: length))
    if bytes.first == UInt8(truncatingIfNeeded: reportID) { bytes.removeFirst() }
    transport.receivedInput(id: UInt8(truncatingIfNeeded: reportID), bytes: bytes)
}
