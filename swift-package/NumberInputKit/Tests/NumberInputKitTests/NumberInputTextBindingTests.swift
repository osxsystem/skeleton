import XCTest
@testable import NumberInputKit

/// Port of `NumberInputTextBindingTest.kt` (number-input 2.5.0), plus the minus-sign rule.
///
/// Three Kotlin cases have no counterpart. A state seeded with both a value and a text cannot be
/// written here, because the two seeds are separate initializers. A value-bound state refusing an
/// external text, and the reverse, are `precondition`s, which trap rather than throw, so they cannot
/// be asserted from a test.
final class NumberInputTextBindingTests: XCTestCase {

    private let fake = FakeLocaleNumberFormatter()

    private func textBound(
        initialText: String = "",
        significantDigits: Int = 6,
        minimumFractionDigits: Int? = 2,
        locale: String = "en-US",
        allowNegative: Bool = false
    ) -> NumberInputState {
        let s = NumberInputState(
            formatter: fake,
            initialText: initialText,
            config: NumberInputConfig(
                significantDigits: significantDigits,
                locale: locale,
                allowNegative: allowNegative,
                minimumFractionDigits: minimumFractionDigits
            )
        )
        s.onFocusChanged(true)
        return s
    }

    func testAnEighteenDigitAmountSurvivesTheCommit() {
        let s = textBound()

        s.type("999999999999.999999")
        s.onFocusChanged(false)

        XCTAssertEqual(s.rawText, "999999999999.999999")
    }

    func testAValueBoundFieldStillRoundsTheSameAmountThroughADouble() {
        let s = NumberInputState(
            formatter: fake,
            config: NumberInputConfig(significantDigits: 6, allowNegative: false)
        )
        s.onFocusChanged(true)

        s.type("999999999999.999999")
        s.onFocusChanged(false)

        XCTAssertEqual(s.rawText, "1000000000000.000000")
    }

    func testARateFinerThanTheMinimumKeepsEveryTypedDigit() {
        let s = textBound()

        s.type("0.0825")
        s.onFocusChanged(false)

        XCTAssertEqual(s.rawText, "0.0825")
    }

    func testTheCommitPadsTheFractionToTheMinimum() {
        let s = textBound()

        s.type("2.5")
        s.onFocusChanged(false)

        XCTAssertEqual(s.rawText, "2.50")
        XCTAssertEqual(s.value, 2.5)
    }

    func testAWholeNumberGainsTheMinimumFraction() {
        let s = textBound()

        s.type("50")
        s.onFocusChanged(false)

        XCTAssertEqual(s.rawText, "50.00")
    }

    func testAWholeNumberFieldWithNoMinimumStaysAsTyped() {
        let s = textBound(significantDigits: 0, minimumFractionDigits: 0)

        s.type("25000")
        s.onFocusChanged(false)

        XCTAssertEqual(s.rawText, "25000")
    }

    func testTheCommitDropsATrailingSeparator() {
        let s = textBound(minimumFractionDigits: 0)

        s.type("12.")
        s.onFocusChanged(false)

        XCTAssertEqual(s.rawText, "12")
    }

    func testTheCommitAddsALeadingZero() {
        let s = textBound(minimumFractionDigits: 0)

        s.type(".5")
        s.onFocusChanged(false)

        XCTAssertEqual(s.rawText, "0.5")
    }

    func testALoneSeparatorCommitsAsEmpty() {
        let s = textBound()

        s.type(".")
        s.onFocusChanged(false)

        XCTAssertEqual(s.rawText, "")
        XCTAssertNil(s.value)
    }

    func testASeedPastTheCapOpensAndCommitsAsGiven() {
        let s = textBound(initialText: "50.55", significantDigits: 0, minimumFractionDigits: 0)

        s.onFocusChanged(false)

        XCTAssertEqual(s.rawText, "50.55")
    }

    func testASeedPastTheCapRefusesAFurtherKeystroke() {
        let s = textBound(initialText: "50.55", significantDigits: 0, minimumFractionDigits: 0)

        s.onTextChange("50.556")

        XCTAssertEqual(s.rawText, "50.55")
    }

    func testASeedPastTheCapCanBeCorrectedByDeleting() {
        let s = textBound(initialText: "50.55", significantDigits: 0, minimumFractionDigits: 0)

        s.onTextChange("50.5")
        XCTAssertEqual(s.rawText, "50.5")
        s.onTextChange("50.")
        XCTAssertEqual(s.rawText, "50.")
        s.onTextChange("50")

        XCTAssertEqual(s.rawText, "50")
        XCTAssertEqual(s.value, 50.0)
    }

    func testACommaKeystrokeInAnEnUSFieldBecomesAPoint() {
        let s = textBound()

        s.type("2,5")

        XCTAssertEqual(s.rawText, "2.5")
    }

    func testAPastedGroupedThousandReadsAsOneThousand() {
        let s = textBound()

        s.onTextChange("1,000")

        XCTAssertEqual(s.rawText, "1000")
        XCTAssertEqual(s.value, 1000.0)
    }

    func testAPasteWithTwoDecimalPointsIsRefused() {
        let s = textBound(initialText: "7")

        s.onTextChange("1.2.3")

        XCTAssertEqual(s.rawText, "7")
    }

    func testATypedFractionDigitPastTheCapIsRefused() {
        let s = textBound(significantDigits: 2)

        s.type("1.234")

        XCTAssertEqual(s.rawText, "1.23")
    }

    func testAMinusIsRefusedWhenNegativesAreOff() {
        let s = textBound(initialText: "5")

        s.onTextChange("-5")

        XCTAssertEqual(s.rawText, "5")
    }

    func testALeadingMinusIsAcceptedWhenNegativesAreOn() {
        let s = textBound(allowNegative: true)

        s.type("-5")

        XCTAssertEqual(s.rawText, "-5")
        XCTAssertEqual(s.value, -5.0)
    }

    func testASecondMinusIsRefused() {
        let s = textBound(allowNegative: true)

        s.type("--")

        XCTAssertEqual(s.rawText, "-")
    }

    func testAMinusAfterADigitIsRefused() {
        let s = textBound(allowNegative: true)

        s.type("12-3")

        XCTAssertEqual(s.rawText, "123")
        XCTAssertEqual(s.value, 123.0)
    }

    func testANegativeSeedInAnUnsignedFieldCanBeErasedOneKeystrokeAtATime() {
        let s = textBound(initialText: "-5", allowNegative: false)

        s.onTextChange("-")
        XCTAssertEqual(s.rawText, "-")
        XCTAssertNil(s.value)

        s.onTextChange("")
        XCTAssertEqual(s.rawText, "")
        XCTAssertNil(s.value)
    }

    func testTheSignToggleFlipsTheTextWithoutReformattingIt() {
        let s = textBound(allowNegative: true)
        s.type("999999999999.999999")

        s.toggleSign()

        XCTAssertEqual(s.rawText, "-999999999999.999999")
    }

    func testTheDecimalSeparatorFollowsTheLocale() {
        let s = textBound(locale: "de-DE")

        s.type("1234.5")
        s.onFocusChanged(false)

        XCTAssertEqual(s.rawText, "1234,50")
    }

    func testAnExternalTextIsIgnoredMidEdit() {
        let s = textBound(initialText: "1")
        s.type("2")

        s.syncExternalText("99")

        XCTAssertEqual(s.rawText, "12")
    }

    func testAnExternalTextLandsAsGivenWhileIdle() {
        let s = textBound(initialText: "1")
        s.onFocusChanged(false)

        s.syncExternalText("38.5")

        XCTAssertEqual(s.rawText, "38.5")
        XCTAssertEqual(s.value, 38.5)
    }

    func testAKeypadDigitReplacesALoadedZeroText() {
        let s = textBound(initialText: "0")

        s.pressDigit(3)

        XCTAssertEqual(s.rawText, "3")
        XCTAssertEqual(s.value, 3.0)
    }
}

/// Port of `AndroidTextBindingTest.kt`: the same commit through the platform formatter rather than
/// the fake, so a separator the real `NumberFormatter` reports is what the padding writes.
final class LocaleFormatterTextBindingTests: XCTestCase {

    private func textBound(locale: String, significantDigits: Int, minimumFractionDigits: Int) -> NumberInputState {
        let s = NumberInputState(
            initialText: "",
            config: NumberInputConfig(
                significantDigits: significantDigits,
                locale: locale,
                allowNegative: false,
                minimumFractionDigits: minimumFractionDigits
            )
        )
        s.onFocusChanged(true)
        return s
    }

    private func typeAndCommit(_ keys: String, into s: NumberInputState) -> String {
        s.type(keys)
        s.onFocusChanged(false)
        return s.rawText
    }

    func testAnEighteenDigitAmountStaysAsTyped() {
        let s = textBound(locale: "en-US", significantDigits: 6, minimumFractionDigits: 2)

        XCTAssertEqual(typeAndCommit("999999999999.999999", into: s), "999999999999.999999")
    }

    func testADollarAmountPadsToCents() {
        let s = textBound(locale: "en-US", significantDigits: 6, minimumFractionDigits: 2)

        XCTAssertEqual(typeAndCommit("2.5", into: s), "2.50")
    }

    func testAWholeDongAmountStaysWhole() {
        let s = textBound(locale: "vi-VN", significantDigits: 0, minimumFractionDigits: 0)

        XCTAssertEqual(typeAndCommit("25000", into: s), "25000")
    }

    func testThePaddingUsesTheLocaleSeparator() {
        let s = textBound(locale: "de-DE", significantDigits: 6, minimumFractionDigits: 2)

        XCTAssertEqual(typeAndCommit("1234.5", into: s), "1234,50")
    }

    func testAValueBoundFieldTrimsFormatterZerosToTheMinimum() {
        func seeded(_ value: Double) -> String {
            NumberInputState(
                initialValue: value,
                config: NumberInputConfig(significantDigits: 6, minimumFractionDigits: 2)
            ).rawText
        }

        XCTAssertEqual(seeded(2.5), "2.50")
        XCTAssertEqual(seeded(0.0825), "0.0825")
    }
}

extension NumberInputState {
    func type(_ keys: String) {
        for key in keys { onTextChange(rawText + String(key)) }
    }
}
