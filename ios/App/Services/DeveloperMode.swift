import Darwin

/// Whether Developer Mode is on. Apple has no call for it and doesn't document this value, so a later iOS may refuse it.
enum DeveloperMode {
    /// `nil`: iOS doesn't say. Never take that for off. In the simulator it is the Mac's own answer.
    static var isOn: Bool? { read("security.mac.amfi.developer_mode_status") }

    static func read(_ name: String) -> Bool? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        guard sysctlbyname(name, &value, &size, nil, 0) == 0, size == MemoryLayout<Int32>.size else { return nil }
        return value != 0
    }
}
