import XCTest
@testable import NumberInputKit

/// Port of `MinimumFractionDigitsTest.kt` (number-input 2.5.0) for a value-bound field.
///
/// The two Kotlin cases that refuse a minimum above the cap or below zero have no counterpart: the
/// Swift guard is a `precondition`, which traps rather than throwing, so it cannot be asserted from
/// a test.
final class MinimumFractionDigitsTests: XCTestCase {

    private let fake = FakeLocaleNumberFormatter()

    private func valueBound(_ initialValue: Double?, minimumFractionDigits: Int?) -> NumberInputState {
        NumberInputState(
            formatter: fake,
            initialValue: initialValue,
            config: NumberInputConfig(significantDigits: 6, minimumFractionDigits: minimumFractionDigits)
        )
    }

    func testNoMinimumKeepsTheFixedWidth() {
        XCTAssertEqual(valueBound(2.5, minimumFractionDigits: nil).rawText, "2.500000")
    }

    func testAValueBoundFieldTrimsTheFormatterZerosToTheMinimum() {
        XCTAssertEqual(valueBound(2.5, minimumFractionDigits: 2).rawText, "2.50")
    }

    func testAValueBoundFieldKeepsSignificantFractionDigitsPastTheMinimum() {
        XCTAssertEqual(valueBound(0.0825, minimumFractionDigits: 2).rawText, "0.0825")
    }

    func testAMinimumOfZeroDropsTheSeparatorOfAWholeValue() {
        XCTAssertEqual(valueBound(25000.0, minimumFractionDigits: 0).rawText, "25000")
    }

    func testAValueBoundCommitTrimsToTheMinimum() {
        let s = valueBound(nil, minimumFractionDigits: 2)
        s.onFocusChanged(true)

        s.type("2.5")
        s.onFocusChanged(false)

        XCTAssertEqual(s.rawText, "2.50")
    }

    func testTheMinimumMayEqualTheCap() {
        let config = NumberInputConfig(significantDigits: 2, minimumFractionDigits: 2)

        XCTAssertEqual(config.minimumFractionDigits, 2)
    }
}
