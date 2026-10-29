import Foundation
import Testing
@testable import VenedigCore

@Suite struct SimCtlTests {
    static let devicesJSON = """
    {"devices":{
      "com.apple.CoreSimulator.SimRuntime.iOS-27-1":[
        {"dataPath":"/tmp/x/A/data","dataPathSize":18341888,"udid":"A","isAvailable":true,"state":"Shutdown","name":"iPhone Duo"}],
      "com.apple.CoreSimulator.SimRuntime.iOS-27-0":[
        {"dataPath":"/tmp/x/B/data","dataPathSize":3982544896,"logPathSize":577536,"udid":"B","lastUsedAt":"2026-10-29T21:34:38Z","isAvailable":true,"state":"Booted","name":"iPhone 18 Pro"}],
      "com.apple.CoreSimulator.SimRuntime.iOS-18-0":[
        {"dataPath":"/tmp/x/C/data","dataPathSize":1000,"udid":"C","isAvailable":false,"availabilityError":"runtime profile not found","state":"Shutdown","name":"Old iPhone"}],
      "com.apple.CoreSimulator.SimRuntime.tvOS-27-0":[]
    }}
    """

    static let runtimesJSON = """
    {"R1":{"build":"24A434","deletable":true,"identifier":"R1","runtimeIdentifier":"com.apple.CoreSimulator.SimRuntime.iOS-27-0","platformIdentifier":"com.apple.platform.iphonesimulator","sizeBytes":8067000161,"state":"Ready","version":"27.0","lastUsedAt":"2026-10-29T21:35:19Z"},
     "R2":{"build":"24A94425","deletable":true,"identifier":"R2","runtimeIdentifier":"com.apple.CoreSimulator.SimRuntime.iOS-27-1","platformIdentifier":"com.apple.platform.iphonesimulator","sizeBytes":7874743137,"state":"Ready","version":"27.1"},
     "R3":{"build":"22A1","deletable":true,"identifier":"R3","runtimeIdentifier":"com.apple.CoreSimulator.SimRuntime.tvOS-27-0","platformIdentifier":"com.apple.platform.appletvsimulator","sizeBytes":5000000000,"state":"Ready","version":"27.0"}}
    """

    @Test func devices() async throws {
        let list = try JSONDecoder().decode(SimCtl.DeviceList.self, from: Data(Self.devicesJSON.utf8))
        let findings = try await SimulatorDevicesRule().findings(from: list, ctx: ScanContext())
        #expect(findings.count == 3)
        let booted = findings.first { $0.name == "iPhone 18 Pro" }
        let expectedBytes: Int64 = 3_982_544_896 + 577_536
        #expect(booted?.bytes == expectedBytes)
        #expect(booted?.detail.contains("booted") == true)
        #expect(booted?.selectedByDefault == false)
        let old = findings.first { $0.name == "Old iPhone" }
        #expect(old?.selectedByDefault == true && old?.risk == .safe)
        #expect(old?.action == .command(["xcrun", "simctl", "delete", "C"]))
    }

    @Test func runtimes() throws {
        let runtimes = try JSONDecoder().decode([String: SimCtl.Runtime].self, from: Data(Self.runtimesJSON.utf8))
        let devices = try JSONDecoder().decode(SimCtl.DeviceList.self, from: Data(Self.devicesJSON.utf8))
        let findings = SimulatorRuntimesRule().findings(runtimes: Array(runtimes.values), devices: devices, ctx: ScanContext())
        #expect(findings.count == 3)
        #expect(findings.first { $0.name.hasPrefix("iOS 27.0") }?.selectedByDefault == false)
        #expect(findings.first { $0.name.hasPrefix("iOS 27.1") }?.selectedByDefault == false)
        let tv = findings.first { $0.name.hasPrefix("tvOS 27.0") }
        #expect(tv?.selectedByDefault == true)
        #expect(tv?.action == .command(["xcrun", "simctl", "runtime", "delete", "R3"]))
    }

    @Test func platformName() {
        #expect(SimCtl.platformName("com.apple.CoreSimulator.SimRuntime.iOS-27-1") == "iOS 27.1")
        #expect(SimCtl.platformName("com.apple.CoreSimulator.SimRuntime.xrOS-2-0") == "xrOS 2.0")
    }
}
