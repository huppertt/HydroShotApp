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

    func testEEGQualityEstimatorAllowsFairAmplitudeBelowPoorThreshold() throws {
        let samples = (0..<1_000).map { index in
            index.isMultiple(of: 2) ? 3_000.0 : -3_000.0
        }

        let report = try XCTUnwrap(EEGQualityEstimator.evaluate(samples: samples))

        XCTAssertEqual(report.channel?.stdRawUnits, 3_000)
        XCTAssertEqual(report.channel?.level, .good)
        XCTAssertTrue(report.allGood)
    }

    func testEEGQualityEstimatorKeepsThresholdBoundaryAtFairLevel() throws {
        let samples = (0..<1_000).map { index in
            index.isMultiple(of: 2) ? 3_500.0 : -3_500.0
        }

        let report = try XCTUnwrap(EEGQualityEstimator.evaluate(samples: samples))

        XCTAssertEqual(report.channel?.stdRawUnits, 3_500)
        XCTAssertEqual(report.channel?.level, .good)
    }

    func testEEGQualityEstimatorMarksAmplitudeAbovePoorThresholdAsPoor() throws {
        let samples = (0..<1_000).map { index in
            index.isMultiple(of: 2) ? 3_600.0 : -3_600.0
        }

        let report = try XCTUnwrap(EEGQualityEstimator.evaluate(samples: samples))

        XCTAssertEqual(report.channel?.stdRawUnits, 3_600)
        XCTAssertEqual(report.channel?.level, .poor)
        XCTAssertFalse(report.allGood)
    }

    func testEEGDecoderReadsSignedSamplesAndCounterFromFixedFrame() throws {
        var packet = [UInt8](repeating: 0, count: 92)
        for sample in 0..<10 {
            let offset = 12 + sample * 7
            let signedValue: Int32 = sample == 0 ? -1 : Int32(sample)
            let encoded = UInt32(bitPattern: signedValue) & 0x00FF_FFFF
            packet[offset] = UInt8(encoded & 0xFF)
            packet[offset + 1] = UInt8((encoded >> 8) & 0xFF)
            packet[offset + 2] = UInt8((encoded >> 16) & 0xFF)

            let counter = UInt16(100 + sample)
            packet[offset + 5] = UInt8(counter & 0xFF)
            packet[offset + 6] = UInt8(counter >> 8)
        }

        let decoded = decode_eeg(Data(packet))
        XCTAssertEqual(decoded["eeg"]?.count, 10)
        XCTAssertEqual(decoded["eeg"]?.first, -1)
        XCTAssertEqual(decoded["sampleCounter"], (100..<110).map(Double.init))
        XCTAssertEqual(decoded["acc"]?.count, 6)
    }

    func testEEGDecoderRejectsTruncatedFrame() {
        XCTAssertTrue(decode_eeg(Data(repeating: 0, count: 91)).isEmpty)
    }

    func testEEGSampleCounterTrackerCountsGapsDuplicatesAndWrap() {
        var tracker = EEGSampleCounterTracker()
        tracker.append([65_534, 65_535, 0, 2, 2])

        XCTAssertEqual(tracker.missingSamples, 1)
        XCTAssertEqual(tracker.duplicateSamples, 1)
        XCTAssertEqual(tracker.counterResets, 0)
    }
}
