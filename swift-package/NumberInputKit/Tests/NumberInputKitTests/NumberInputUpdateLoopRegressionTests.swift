#if canImport(UIKit)
import Observation
import ObjectiveC
import SwiftUI
import UIKit
import XCTest
@testable import NumberInputKit

/// On iOS 27 a toolbar item's `accessibilityLabel` setter, under VoiceOver or UI automation, reads
/// and writes Observation-tracked state, and SwiftUI re-runs `updateUIView` when state it read there
/// is written. A field that rewrote its toolbar items on every update therefore scheduled its own
/// next update: after an edit and a switch to dark the showcase spun at over 100% CPU (2.5.0 round 2).
///
/// A unit test runs without the accessibility runtime, so these tests make every write to a toolbar
/// item read and write Observation-tracked state the same way. The first test shows the harness
/// reproduces the loop for an update that writes every time; the second requires the field to settle.
@MainActor
final class NumberInputUpdateLoopRegressionTests: XCTestCase {

    override func setUpWithError() throws {
        try super.setUpWithError()
        guard #available(iOS 17.0, *) else {
            throw XCTSkip("Observation tracking of UIKit writes needs iOS 17")
        }
        XCTAssertTrue(ObservedBarItemWrites.isInstalled, "Could not observe UIBarButtonItem writes")
        ObservedBarItemWrites.count = 0
        ObservedBarItemWrites.isActive = true
    }

    override func tearDown() {
        ObservedBarItemWrites.isActive = false
        super.tearDown()
    }

    func testTheHarnessKeepsAnUpdateThatAlwaysWritesItsItemLooping() {
        let counter = UpdateCounter()
        let mounted = mount(ItemRewritingRoot(counter: counter))
        defer { mounted.unmount() }
        runMainRunLoop(for: 0.3)

        mounted.window.overrideUserInterfaceStyle = .dark
        runMainRunLoop(until: { counter.writesLeft == 0 }, timeout: 2)

        XCTAssertEqual(
            counter.writesLeft,
            0,
            "The harness did not reproduce the update loop on this OS, so the field test proves nothing here"
        )
        let updatesWhenWritesStopped = counter.updates
        runMainRunLoop(for: 0.2)
        XCTAssertLessThanOrEqual(
            counter.updates - updatesWhenWritesStopped,
            2,
            "The looping host kept updating after its writes stopped"
        )
    }

    func testAnEditThenASwitchToDarkLetsTheFieldSettle() throws {
        let formatter = CountingFormatter()
        let model = TextModel("")
        let mounted = mount(TextFieldRoot(model: model, formatter: formatter))
        defer { mounted.unmount() }
        runMainRunLoop(for: 0.3)
        let textField = try XCTUnwrap(findTextField(in: mounted.host.view))
        let coordinator = try XCTUnwrap(textField.delegate as? NumberInputUITextField.Coordinator)

        XCTAssertTrue(textField.becomeFirstResponder())
        runMainRunLoop(for: 0.2)
        textField.text = (textField.text ?? "") + "3"
        coordinator.textChanged(textField)
        runMainRunLoop(for: 0.2)
        XCTAssertTrue(textField.resignFirstResponder())
        runMainRunLoop(for: 0.3)
        XCTAssertEqual(model.text, "3.00")
        XCTAssertGreaterThan(
            ObservedBarItemWrites.count,
            0,
            "The field's toolbar items were never written through the observed setters"
        )

        formatter.liveFormats = 0
        mounted.window.overrideUserInterfaceStyle = .dark
        runMainRunLoop(for: 0.5)
        let formatsWhileSwitching = formatter.liveFormats
        formatter.liveFormats = 0
        runMainRunLoop(for: 0.5)

        XCTAssertLessThanOrEqual(
            formatsWhileSwitching,
            6,
            "Switching to dark should cost two body evaluations and two updates at most"
        )
        XCTAssertEqual(
            formatter.liveFormats,
            0,
            "The field kept updating after the switch to dark settled"
        )
    }

    private func mount<Root: View>(_ root: Root) -> Mounted<Root> {
        let host = UIHostingController(rootView: root)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        return Mounted(window: window, host: host) { self.runMainRunLoop(for: 0.1) }
    }

    private func findTextField(in view: UIView) -> NumberInputNativeTextField? {
        if let field = view as? NumberInputNativeTextField { return field }
        return view.subviews.lazy.compactMap { self.findTextField(in: $0) }.first
    }

    private func runMainRunLoop(for interval: TimeInterval) {
        runMainRunLoop(until: { false }, timeout: interval)
    }

    private func runMainRunLoop(until condition: () -> Bool, timeout: TimeInterval) {
        let deadline = Date(timeIntervalSinceNow: timeout)
        while !condition(), Date() < deadline {
            _ = RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01))
        }
    }
}

/// Makes each write to a `UIBarButtonItem` read and then write an Observation-tracked property of
/// that item, as `-[UIBarButtonItem _updateView]` does on iOS 27 when the accessibility runtime
/// sets its label. The setters keep forwarding to UIKit's own, and record nothing while inactive.
@MainActor
private enum ObservedBarItemWrites {
    static var isActive = false
    static var count = 0
    private static var stateKey: UInt8 = 0

    static let isInstalled: Bool = {
        let objectSetters = [
            #selector(setter: UIBarButtonItem.title),
            #selector(setter: UIBarButtonItem.tintColor),
            NSSelectorFromString("setAccessibilityLabel:")
        ]
        let installed = objectSetters.map(observeObjectSetter) + [observeEnabledSetter()]
        return !installed.contains(false)
    }()

    private static func observeObjectSetter(_ selector: Selector) -> Bool {
        guard let method = class_getInstanceMethod(UIBarButtonItem.self, selector) else { return false }
        typealias Setter = @convention(c) (AnyObject, Selector, AnyObject?) -> Void
        let forward = unsafeBitCast(method_getImplementation(method), to: Setter.self)
        let observing: @convention(block) (AnyObject, AnyObject?) -> Void = { item, value in
            forward(item, selector, value)
            MainActor.assumeIsolated { record(item) }
        }
        install(imp_implementationWithBlock(observing), replacing: method, selector: selector)
        return true
    }

    private static func observeEnabledSetter() -> Bool {
        let selector = #selector(setter: UIBarButtonItem.isEnabled)
        guard let method = class_getInstanceMethod(UIBarButtonItem.self, selector) else { return false }
        typealias Setter = @convention(c) (AnyObject, Selector, Bool) -> Void
        let forward = unsafeBitCast(method_getImplementation(method), to: Setter.self)
        let observing: @convention(block) (AnyObject, Bool) -> Void = { item, enabled in
            forward(item, selector, enabled)
            MainActor.assumeIsolated { record(item) }
        }
        install(imp_implementationWithBlock(observing), replacing: method, selector: selector)
        return true
    }

    /// Adds the override on `UIBarButtonItem` itself when the setter is inherited, so no other
    /// class sees it, and replaces the item's own implementation otherwise.
    private static func install(_ implementation: IMP, replacing method: Method, selector: Selector) {
        let added = class_addMethod(
            UIBarButtonItem.self,
            selector,
            implementation,
            method_getTypeEncoding(method)
        )
        if !added { method_setImplementation(method, implementation) }
    }

    private static func record(_ item: AnyObject) {
        guard isActive, #available(iOS 17.0, *) else { return }
        count += 1
        state(of: item).recordWrite()
    }

    @available(iOS 17.0, *)
    private static func state(of item: AnyObject) -> ObservedItemState {
        if let state = objc_getAssociatedObject(item, &stateKey) as? ObservedItemState { return state }
        let state = ObservedItemState()
        objc_setAssociatedObject(item, &stateKey, state, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return state
    }
}

@available(iOS 17.0, *)
private final class ObservedItemState: Observable {
    private let registrar = ObservationRegistrar()
    private var revision = 0

    func recordWrite() {
        registrar.access(self, keyPath: \.revision)
        registrar.withMutation(of: self, keyPath: \.revision) { revision += 1 }
    }
}

private final class UpdateCounter {
    static let writeBudget = 100
    var updates = 0
    var writesLeft = writeBudget
}

private struct ItemRewritingRoot: View {
    let counter: UpdateCounter
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ItemRewritingView(colorScheme: colorScheme, counter: counter)
    }
}

/// Writes its toolbar item on every update whether or not anything changed, as the field's
/// `syncToolbar` did before 2.5.0 round 2, until it has spent ``UpdateCounter/writeBudget`` writes.
///
/// The budget is what ends the loop, not a deadline: in the simulator each write invalidates the
/// hosting view's layout inside the same Core Animation commit that ran the update, so the main
/// thread never returns to the run loop and a deadline checked between run-loop turns is never
/// read (2.5.0 round 2 QA: the unbounded control ran 30 minutes at 98% CPU in one commit). A view
/// that settles writes once or twice per switch; spending the whole budget after one switch is the
/// loop, and the write that is not made lets the commit finish.
private struct ItemRewritingView: UIViewRepresentable {
    let colorScheme: ColorScheme
    let counter: UpdateCounter

    func makeCoordinator() -> UIBarButtonItem {
        UIBarButtonItem(title: "Done", style: .done, target: nil, action: nil)
    }

    func makeUIView(context: Context) -> UIView { UIView() }

    func updateUIView(_ view: UIView, context: Context) {
        counter.updates += 1
        guard counter.writesLeft > 0 else { return }
        counter.writesLeft -= 1
        context.coordinator.accessibilityLabel = "Done"
    }
}

/// Counts the field's formatting, which every update and every body evaluation of the field does
/// once per read of its display text.
private final class CountingFormatter: LocaleNumberFormatter {
    private let base = FakeLocaleNumberFormatter()
    var liveFormats = 0

    func format(_ value: Double, significantDigits: Int, locale: String) -> String {
        base.format(value, significantDigits: significantDigits, locale: locale)
    }

    func parse(_ rawText: String, locale: String) -> Double? { base.parse(rawText, locale: locale) }

    func formatLive(_ rawText: String, locale: String) -> String {
        liveFormats += 1
        return base.formatLive(rawText, locale: locale)
    }

    func decimalSeparator(locale: String) -> String { base.decimalSeparator(locale: locale) }

    func groupingSeparator(locale: String) -> String { base.groupingSeparator(locale: locale) }
}

private final class TextModel: ObservableObject {
    @Published var text: String

    init(_ text: String) { self.text = text }
}

/// Re-renders on every write to the bound text, as the showcase's labels do.
private struct TextFieldRoot: View {
    @ObservedObject var model: TextModel
    let formatter: CountingFormatter

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("text = \"\(model.text)\"")
            NumberInputField(
                text: $model.text,
                config: NumberInputConfig(
                    significantDigits: 6,
                    locale: "en-US",
                    allowNegative: false,
                    minimumFractionDigits: 2
                ),
                formatter: formatter
            )
        }
        .padding(16)
    }
}

@MainActor
private struct Mounted<Root: View> {
    let window: UIWindow
    let host: UIHostingController<Root>
    let drain: () -> Void

    func unmount() {
        window.endEditing(true)
        window.isHidden = true
        window.rootViewController = nil
        drain()
    }
}
#endif
