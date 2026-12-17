#if canImport(UIKit)
import SwiftUI
import UIKit
import XCTest
@testable import NumberInputKit

/// Port of `IosTextBindingTest.kt` (number-input 2.5.0): the text binding through the mounted
/// `UITextField`, its grouped buffer and its commit, with a parent that re-renders on every write.
@MainActor
final class NumberInputTextBindingUIKitTests: XCTestCase {

    func testAnEighteenDigitAmountShowsGroupedAndBindsAsTyped() throws {
        let harness = try mount(TextModel(""))
        defer { harness.unmount() }
        XCTAssertTrue(harness.textField.becomeFirstResponder())
        drainMainRunLoop()

        harness.type("999999999999.999999")
        XCTAssertEqual(harness.textField.text, "999,999,999,999.999999")
        XCTAssertEqual(harness.model.text, "999999999999.999999")

        XCTAssertTrue(harness.textField.resignFirstResponder())
        drainMainRunLoop()

        XCTAssertEqual(harness.textField.text, "999,999,999,999.999999")
        XCTAssertEqual(harness.model.text, "999999999999.999999")
    }

    func testACommaDecimalKeyShowsAPointAndPadsOnCommit() throws {
        let harness = try mount(TextModel(""))
        defer { harness.unmount() }
        XCTAssertTrue(harness.textField.becomeFirstResponder())
        drainMainRunLoop()

        harness.type("2,5")
        XCTAssertEqual(harness.textField.text, "2.5")
        XCTAssertEqual(harness.model.text, "2.5")

        XCTAssertTrue(harness.textField.resignFirstResponder())
        drainMainRunLoop()

        XCTAssertEqual(harness.textField.text, "2.50")
        XCTAssertEqual(harness.model.text, "2.50")
    }

    func testASeedPastTheCapOpensGroupedAndAsGiven() throws {
        let harness = try mount(TextModel("5000.55"), significantDigits: 0, minimumFractionDigits: 0)
        defer { harness.unmount() }

        XCTAssertEqual(harness.textField.text, "5,000.55")

        XCTAssertTrue(harness.textField.becomeFirstResponder())
        drainMainRunLoop()
        XCTAssertTrue(harness.textField.resignFirstResponder())
        drainMainRunLoop()

        XCTAssertEqual(harness.textField.text, "5,000.55")
        XCTAssertEqual(harness.model.text, "5000.55")
    }

    func testAParentTextLandsWhileIdleAndIsIgnoredMidEdit() throws {
        let harness = try mount(TextModel("1"))
        defer { harness.unmount() }

        harness.model.text = "38.5"
        drainMainRunLoop()
        XCTAssertEqual(harness.textField.text, "38.5")

        XCTAssertTrue(harness.textField.becomeFirstResponder())
        drainMainRunLoop()
        harness.type("2")
        harness.model.text = "99"
        drainMainRunLoop()

        XCTAssertEqual(harness.textField.text, "38.52")
    }

    private func mount(
        _ model: TextModel,
        significantDigits: Int = 6,
        minimumFractionDigits: Int = 2
    ) throws -> TextHarness {
        let root = TextBoundRoot(
            model: model,
            config: NumberInputConfig(
                significantDigits: significantDigits,
                locale: "en-US",
                allowNegative: false,
                minimumFractionDigits: minimumFractionDigits
            )
        )
        let host = UIHostingController(rootView: root)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        drainMainRunLoop()

        let textField = try XCTUnwrap(findTextField(in: host.view))
        let coordinator = try XCTUnwrap(textField.delegate as? NumberInputUITextField.Coordinator)
        return TextHarness(model: model, window: window, textField: textField, coordinator: coordinator) {
            self.drainMainRunLoop()
        }
    }

    private func findTextField(in view: UIView) -> NumberInputNativeTextField? {
        if let field = view as? NumberInputNativeTextField { return field }
        return view.subviews.lazy.compactMap { self.findTextField(in: $0) }.first
    }

    private func drainMainRunLoop() {
        var completed = false
        Task { @MainActor in
            for _ in 0..<5 { await Task.yield() }
            completed = true
        }
        let deadline = Date(timeIntervalSinceNow: 1)
        while !completed, Date() < deadline {
            _ = RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01))
        }
    }
}

private final class TextModel: ObservableObject {
    @Published var text: String

    init(_ text: String) { self.text = text }
}

private struct TextBoundRoot: View {
    @ObservedObject var model: TextModel
    let config: NumberInputConfig

    var body: some View {
        NumberInputField(text: $model.text, config: config)
    }
}

@MainActor
private struct TextHarness {
    let model: TextModel
    let window: UIWindow
    let textField: NumberInputNativeTextField
    let coordinator: NumberInputUITextField.Coordinator
    let drain: () -> Void

    /// One keystroke at a time at the end of the grouped buffer, as the system keyboard delivers it.
    func type(_ keys: String) {
        for key in keys {
            textField.text = (textField.text ?? "") + String(key)
            coordinator.textChanged(textField)
        }
    }

    func unmount() {
        textField.resignFirstResponder()
        window.isHidden = true
        window.rootViewController = nil
        drain()
    }
}
#endif
