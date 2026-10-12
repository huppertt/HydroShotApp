import XCTest
@testable import MendiSereniBrainKit

final class MendiSereniBrainKitTests: XCTestCase {
    func testEEGQualityEstimatorRejectsFlatline() throws {
        let report = try XCTUnwrap(EEGQualityEstimator.evaluate(samples: Array(repeating: 0, count: 1_000)))
        XCTAssertFalse(report.allGood)
        XCTAssertEqual(report.channel?.level, .poor)
    }

    func testEEGQualityEstimatorAcceptsUsableAmplitude() throws {
        let samples = (0..<1_000).map { index in
            100 * sin(2 * Double.pi * Double(index) / 100)
        }
        let report = try XCTUnwrap(EEGQualityEstimator.evaluate(samples: samples))
        XCTAssertTrue(report.allGood)
    }
}
