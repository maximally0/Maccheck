import XCTest
@testable import MacCheckCore

final class ModelsTests: XCTestCase {
    func testQuickDoesNotLoadHardware() {
        XCTAssertTrue(Mode.quick.checks.allSatisfy { !$0.isWorkload && $0 != .filesystem })
        XCTAssertTrue(Mode.standard.checks.isSuperset(of: Mode.quick.checks))
        XCTAssertTrue(Mode.forensic.checks.isSuperset(of: Mode.standard.checks))
        XCTAssertFalse(Mode.standard.checks.contains(.discharge))
        XCTAssertFalse(Mode.forensic.checks.contains(.filesystem))
    }

    func testEveryCheckHasAnEstimate() {
        for mode in Mode.allCases {
            for check in Check.allCases { XCTAssertGreaterThan(check.estimate(mode), 0) }
        }
    }

    func testObservationEncodingIsStable() throws {
        let result = Finding("test", .hardware, "Fixture", "Apple M1", samples: [.nan, 0.3, .infinity])
        let encoded = try JSONEncoder().encode(result)
        XCTAssertEqual(result.samples, [0.3])
        XCTAssertEqual(result, try JSONDecoder().decode(Finding.self, from: encoded))
    }
}
