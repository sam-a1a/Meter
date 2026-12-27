import XCTest
@testable import Meter

final class TrafficRateTests: XCTestCase {
    func testCalculatesBytesPerSecondUsingElapsedTime() {
        var calculator = TrafficRateCalculator()
        XCTAssertNil(calculator.calculate(snapshot("en0", received: 1_000, sent: 2_000, time: 10)))
        let rate = calculator.calculate(snapshot("en0", received: 4_000, sent: 3_000, time: 12))
        XCTAssertEqual(rate?.downloadBytesPerSecond, 1_500)
        XCTAssertEqual(rate?.uploadBytesPerSecond, 500)
    }

    func testInterfaceChangeAndCounterResetDoNotCreateSpikes() {
        var calculator = TrafficRateCalculator()
        XCTAssertNil(calculator.calculate(snapshot("en0", received: 100, sent: 100, time: 1)))
        XCTAssertNil(calculator.calculate(snapshot("utun0", received: 500, sent: 500, time: 2)))
        XCTAssertEqual(calculator.calculate(snapshot("utun0", received: 600, sent: 700, time: 3))?.uploadBytesPerSecond, 200)
        XCTAssertNil(calculator.calculate(snapshot("utun0", received: 10, sent: 10, time: 4)))
        XCTAssertEqual(calculator.calculate(snapshot("utun0", received: 20, sent: 30, time: 5))?.downloadBytesPerSecond, 10)
    }

    func testFormatsDecimalRateUnits() {
        XCTAssertEqual(RateFormatter.string(bytesPerSecond: 0), "0.0 KB/s")
        XCTAssertEqual(RateFormatter.string(bytesPerSecond: 12_500), "12 KB/s")
        XCTAssertEqual(RateFormatter.string(bytesPerSecond: 1_500_000), "1.5 MB/s")
        XCTAssertEqual(RateFormatter.menuBarString(bytesPerSecond: 0), "0.0K")
        XCTAssertEqual(RateFormatter.menuBarString(bytesPerSecond: 12_500), "12K")
        XCTAssertEqual(RateFormatter.menuBarString(bytesPerSecond: 1_500_000), "1.5M")
    }

    private func snapshot(_ name: String, received: UInt64, sent: UInt64, time: TimeInterval) -> TrafficSnapshot {
        TrafficSnapshot(interfaceName: name, receivedBytes: received, sentBytes: sent, timestamp: time)
    }
}

extension TrafficRateTests {
    func testAlertOncePerOutage() {
        var state = Connection.checking
        XCTAssertTrue(state.record(online: false))
        XCTAssertFalse(state.record(online: false))
        XCTAssertFalse(state.record(online: true))
        XCTAssertTrue(state.record(online: false))
    }

    func testHalfSecondRankingCombinesDirectionsAndHelpers() {
        let first = ProcessSample(csv: """
        Browser.999901,100,100,
        Browser.999902,0,0,
        Backup.999903,0,0,
        Stream.999904,0,0,
        Other.999905,0,0,
        Reset.999906,500,0,
        """, time: 1)
        let second = ProcessSample(csv: """
        ,bytes_in,bytes_out,
        Browser.999901,400,100,
        Browser.999902,0,300,
        Backup.999903,0,500,
        Stream.999904,400,0,
        Other.999905,1,1,
        Reset.999906,0,5000,
        New.999907,9000,0,
        """, time: 1.5)
        XCTAssertEqual(second.leaders(since: first), [
            AppTraffic(id: "Browser", down: 600, up: 600),
            AppTraffic(id: "Backup", up: 1000),
            AppTraffic(id: "Stream", down: 800)
        ])
    }
}

extension TrafficRateTests {
    func testExcludesMeterAndProtonBeforeRanking() {
        let names = ["Meter", "ProtonVPN", "ch.protonvpn.ma", "Proton VPN WireGuard", "Browser", "Sync", "Music"]
        func sample(_ active: Bool) -> ProcessSample {
            let rows = names.enumerated().map { index, name in
                "\(name).\(990000 + index),0,\(active ? 100 - index : 0),"
            }
            return ProcessSample(csv: rows.joined(separator: "\n"), time: active ? 1 : 0)
        }
        XCTAssertEqual(sample(true).leaders(since: sample(false)).map(\.id), ["Browser", "Sync", "Music"])
    }
}
