#if canImport(UIKit)
import ObjectiveC
import SwiftUI
import UIKit
import XCTest
@testable import NumberInputKit

/// An appearance change re-renders every field once. Each render must leave the field's intrinsic
/// size alone unless its geometry changed: in 2.5.0 round 1 every render invalidated it, SwiftUI
/// answered with another render, and a switch to dark spun the main thread at over 100% CPU.
@MainActor
final class NumberInputLayoutSettleTests: XCTestCase {

    override func setUp() {
        super.setUp()
        XCTAssertTrue(IntrinsicSizeInvalidations.isRecording, "Could not observe invalidateIntrinsicContentSize")
        IntrinsicSizeInvalidations.reset()
    }

    func testInsetsInvalidateTheIntrinsicSizeOnlyWhenTheyChange() {
        let field = NumberInputNativeTextField()
        let insets = UIEdgeInsets(top: 10, left: 12, bottom: 10, right: 12)
        IntrinsicSizeInvalidations.reset()

        field.contentInsets = insets
        XCTAssertEqual(IntrinsicSizeInvalidations.count(for: field), 1)

        field.contentInsets = insets
        XCTAssertEqual(IntrinsicSizeInvalidations.count(for: field), 1)

        field.contentInsets = UIEdgeInsets(top: 4, left: 12, bottom: 4, right: 12)
        XCTAssertEqual(IntrinsicSizeInvalidations.count(for: field), 2)
    }

    func testAnAppearanceChangeInvalidatesEachFieldAtMostOnceAndThenSettles() throws {
        let model = SettleModel()
        let host = UIHostingController(rootView: SettleRoot(model: model))
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        defer {
            window.isHidden = true
            window.rootViewController = nil
            runMainRunLoop(for: 0.1)
        }
        runMainRunLoop(for: 0.3)
        let fields = textFields(in: host.view)
        XCTAssertEqual(fields.count, 4)

        for style in [UIUserInterfaceStyle.dark, .light] {
            IntrinsicSizeInvalidations.reset()
            window.overrideUserInterfaceStyle = style
            runMainRunLoop(for: 0.3)
            for field in fields {
                XCTAssertLessThanOrEqual(
                    IntrinsicSizeInvalidations.count(for: field),
                    1,
                    "Switching to \(style == .dark ? "dark" : "light") invalidated a field's size repeatedly"
                )
            }

            IntrinsicSizeInvalidations.reset()
            runMainRunLoop(for: 0.3)
            for field in fields {
                XCTAssertEqual(
                    IntrinsicSizeInvalidations.count(for: field),
                    0,
                    "A field kept invalidating its size after the appearance change settled"
                )
            }
        }
    }

    private func textFields(in view: UIView) -> [NumberInputNativeTextField] {
        ((view as? NumberInputNativeTextField).map { [$0] } ?? []) + view.subviews.flatMap(textFields(in:))
    }

    private func runMainRunLoop(for interval: TimeInterval) {
        let deadline = Date(timeIntervalSinceNow: interval)
        while Date() < deadline {
            _ = RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01))
        }
    }
}

/// Counts what UIKit's layout receives from each field. The field does not override
/// `invalidateIntrinsicContentSize`, so the test adds an override that counts and forwards to
/// `UITextField`'s own.
@MainActor
private enum IntrinsicSizeInvalidations {
    private static var counts: [ObjectIdentifier: Int] = [:]

    static let isRecording: Bool = {
        let selector = #selector(UIView.invalidateIntrinsicContentSize)
        guard let inherited = class_getInstanceMethod(UITextField.self, selector) else { return false }
        typealias Invalidate = @convention(c) (AnyObject, Selector) -> Void
        let forward = unsafeBitCast(method_getImplementation(inherited), to: Invalidate.self)
        let counting: @convention(block) (AnyObject) -> Void = { field in
            MainActor.assumeIsolated { counts[ObjectIdentifier(field), default: 0] += 1 }
            forward(field, selector)
        }
        return class_addMethod(
            NumberInputNativeTextField.self,
            selector,
            imp_implementationWithBlock(counting),
            method_getTypeEncoding(inherited)
        )
    }()

    static func reset() { counts = [:] }

    static func count(for field: UIView) -> Int { counts[ObjectIdentifier(field), default: 0] }
}

private final class SettleModel: ObservableObject {
    @Published var amount: Double? = 1234.5
    @Published var keypadAmount: Double?
    @Published var unitCost = "38.5"
    @Published var weight = "0"
}

private struct SettleRoot: View {
    @ObservedObject var model: SettleModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                NumberInputField(
                    value: $model.amount,
                    config: NumberInputConfig(significantDigits: 2, locale: "en-US")
                )
                NumberInputField(
                    value: $model.keypadAmount,
                    config: NumberInputConfig(
                        significantDigits: 2,
                        locale: "en-US",
                        useBuiltInKeypad: true,
                        keypadHaptics: false
                    )
                )
                NumberInputField(
                    text: $model.unitCost,
                    config: NumberInputConfig(
                        significantDigits: 6,
                        locale: "en-US",
                        allowNegative: false,
                        minimumFractionDigits: 2
                    )
                )
                NumberInputField(
                    text: $model.weight,
                    config: NumberInputConfig(
                        significantDigits: 4,
                        locale: "en-US",
                        allowNegative: false,
                        useBuiltInKeypad: true,
                        keypadHaptics: false,
                        minimumFractionDigits: 0
                    )
                )
            }
            .padding(16)
        }
    }
}
#endif
