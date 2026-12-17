#if canImport(UIKit)
import Combine
import SwiftUI

/// Locale-aware numeric input with live grouping and either the system decimal keyboard or the
/// opt-in built-in keypad.
///
/// The field owns its ``NumberInputState``. Changes flow out through `value`, or through `text` for
/// a field bound to canonical text; parent-driven changes flow back in only while the field is
/// idle, so they cannot overwrite an in-progress edit.
///
/// Bind `text` when the number is stored as an exact decimal (2.5.0). The text is canonical: no
/// grouping, and the locale's decimal separator. No `Double` stands between the typed text and the
/// binding, so an 18-digit amount survives Done, and the commit pads to
/// ``NumberInputConfig/minimumFractionDigits`` without dropping a typed digit. The bound text seeds
/// the field as given, even past ``NumberInputConfig/significantDigits``.
public struct NumberInputField<LeadingAccessory: View>: View {
    private let binding: NumberInputBinding
    private let config: NumberInputConfig
    private let style: NumberInputStyle
    private let formatter: (any LocaleNumberFormatter)?
    private let accessibilityStrings: NumberInputAccessibilityStrings
    private let leadingAccessory: AnyView?
    private let onPrevious: (() -> Void)?
    private let onNext: (() -> Void)?
    private let focused: Binding<Bool>?

    /// Creates a field whose built-in-keypad toolbar starts with consumer-supplied SwiftUI content.
    /// The content is ignored on the system-keyboard path, where the accessory remains a native
    /// `UIToolbar`.
    ///
    /// Supply `focused` when a parent coordinates Previous and Next across multiple fields. When it
    /// is `nil`, the field keeps focus state internally as before.
    public init(
        value: Binding<Double?>,
        config: NumberInputConfig = NumberInputConfig(),
        style: NumberInputStyle = NumberInputStyle(),
        formatter: (any LocaleNumberFormatter)? = nil,
        accessibilityStrings: NumberInputAccessibilityStrings = NumberInputAccessibilityStrings(),
        onPrevious: (() -> Void)? = nil,
        onNext: (() -> Void)? = nil,
        focused: Binding<Bool>? = nil,
        @ViewBuilder leadingAccessory: () -> LeadingAccessory
    ) {
        self.binding = .value(value)
        self.config = config
        self.style = style
        self.formatter = formatter
        self.accessibilityStrings = accessibilityStrings
        self.leadingAccessory = AnyView(leadingAccessory())
        self.onPrevious = onPrevious
        self.onNext = onNext
        self.focused = focused
    }

    /// Creates a text-bound field whose built-in-keypad toolbar starts with consumer-supplied SwiftUI
    /// content. Every accepted edit and the commit reach `text`.
    public init(
        text: Binding<String>,
        config: NumberInputConfig = NumberInputConfig(),
        style: NumberInputStyle = NumberInputStyle(),
        formatter: (any LocaleNumberFormatter)? = nil,
        accessibilityStrings: NumberInputAccessibilityStrings = NumberInputAccessibilityStrings(),
        onPrevious: (() -> Void)? = nil,
        onNext: (() -> Void)? = nil,
        focused: Binding<Bool>? = nil,
        @ViewBuilder leadingAccessory: () -> LeadingAccessory
    ) {
        self.init(
            binding: .text(text),
            config: config,
            style: style,
            formatter: formatter,
            accessibilityStrings: accessibilityStrings,
            onPrevious: onPrevious,
            onNext: onNext,
            focused: focused,
            leadingAccessory: AnyView(leadingAccessory())
        )
    }

    private init(
        binding: NumberInputBinding,
        config: NumberInputConfig,
        style: NumberInputStyle,
        formatter: (any LocaleNumberFormatter)?,
        accessibilityStrings: NumberInputAccessibilityStrings,
        onPrevious: (() -> Void)?,
        onNext: (() -> Void)?,
        focused: Binding<Bool>?,
        leadingAccessory: AnyView?
    ) {
        self.binding = binding
        self.config = config
        self.style = style
        self.formatter = formatter
        self.accessibilityStrings = accessibilityStrings
        self.leadingAccessory = leadingAccessory
        self.onPrevious = onPrevious
        self.onNext = onNext
        self.focused = focused
    }

    public var body: some View {
        NumberInputFieldCore(
            binding: binding,
            config: config,
            style: style,
            formatter: formatter,
            accessibilityStrings: accessibilityStrings,
            leadingAccessory: leadingAccessory,
            onPrevious: onPrevious,
            onNext: onNext,
            focused: focused
        )
        // A config change changes parsing rules, not merely presentation. Giving the core a new
        // identity rebuilds its state instead of leaving an old locale or digit cap alive.
        .id(NumberInputConfigurationIdentity(config, textBound: binding.isTextBound))
    }
}

public extension NumberInputField where LeadingAccessory == EmptyView {
    /// Creates a field without leading toolbar content. The previous and next controls remain
    /// optional and appear only when their corresponding callback is supplied.
    /// Supply `focused` for parent-controlled focus, or leave it `nil` for internal focus state.
    init(
        value: Binding<Double?>,
        config: NumberInputConfig = NumberInputConfig(),
        style: NumberInputStyle = NumberInputStyle(),
        formatter: (any LocaleNumberFormatter)? = nil,
        accessibilityStrings: NumberInputAccessibilityStrings = NumberInputAccessibilityStrings(),
        onPrevious: (() -> Void)? = nil,
        onNext: (() -> Void)? = nil,
        focused: Binding<Bool>? = nil
    ) {
        self.init(
            binding: .value(value),
            config: config,
            style: style,
            formatter: formatter,
            accessibilityStrings: accessibilityStrings,
            onPrevious: onPrevious,
            onNext: onNext,
            focused: focused,
            leadingAccessory: nil
        )
    }

    /// Creates a text-bound field without leading toolbar content.
    init(
        text: Binding<String>,
        config: NumberInputConfig = NumberInputConfig(),
        style: NumberInputStyle = NumberInputStyle(),
        formatter: (any LocaleNumberFormatter)? = nil,
        accessibilityStrings: NumberInputAccessibilityStrings = NumberInputAccessibilityStrings(),
        onPrevious: (() -> Void)? = nil,
        onNext: (() -> Void)? = nil,
        focused: Binding<Bool>? = nil
    ) {
        self.init(
            binding: .text(text),
            config: config,
            style: style,
            formatter: formatter,
            accessibilityStrings: accessibilityStrings,
            onPrevious: onPrevious,
            onNext: onNext,
            focused: focused,
            leadingAccessory: nil
        )
    }
}

/// Which of the parent's values the field is bound to. The two never mix: a value-bound field
/// publishes only `value` and a text-bound one only `rawText`.
enum NumberInputBinding {
    case value(Binding<Double?>)
    case text(Binding<String>)

    var isTextBound: Bool {
        if case .text = self { return true }
        return false
    }

    var external: NumberInputExternalValue {
        switch self {
        case .value(let value): return .value(value.wrappedValue)
        case .text(let text): return .text(text.wrappedValue)
        }
    }

    func makeState(
        formatter: any LocaleNumberFormatter,
        config: NumberInputConfig
    ) -> NumberInputState {
        switch self {
        case .value(let value):
            return NumberInputState(formatter: formatter, initialValue: value.wrappedValue, config: config)
        case .text(let text):
            return NumberInputState(formatter: formatter, initialText: text.wrappedValue, config: config)
        }
    }

    func publish(value newValue: Double?) {
        guard case .value(let value) = self, value.wrappedValue != newValue else { return }
        value.wrappedValue = newValue
    }

    func publish(text newText: String) {
        guard case .text(let text) = self, text.wrappedValue != newText else { return }
        text.wrappedValue = newText
    }
}

enum NumberInputExternalValue: Equatable {
    case value(Double?)
    case text(String)

    func synchronize(_ state: NumberInputState) {
        switch self {
        case .value(let value): state.syncExternalValue(value)
        case .text(let text): state.syncExternalText(text)
        }
    }
}

private struct NumberInputFieldCore: View {
    private let binding: NumberInputBinding
    private let style: NumberInputStyle
    private let accessibilityStrings: NumberInputAccessibilityStrings
    private let leadingAccessory: AnyView?
    private let onPrevious: (() -> Void)?
    private let onNext: (() -> Void)?
    private let focused: Binding<Bool>?

    @StateObject private var state: NumberInputState
    @State private var localFocused = false
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.isEnabled) private var isEnabled

    init(
        binding: NumberInputBinding,
        config: NumberInputConfig,
        style: NumberInputStyle,
        formatter: (any LocaleNumberFormatter)?,
        accessibilityStrings: NumberInputAccessibilityStrings,
        leadingAccessory: AnyView?,
        onPrevious: (() -> Void)?,
        onNext: (() -> Void)?,
        focused: Binding<Bool>?
    ) {
        self.binding = binding
        self.style = style
        self.accessibilityStrings = accessibilityStrings
        self.leadingAccessory = leadingAccessory
        self.onPrevious = onPrevious
        self.onNext = onNext
        self.focused = focused

        let resolvedFormatter: any LocaleNumberFormatter
        if let formatter {
            resolvedFormatter = formatter
        } else {
            resolvedFormatter = newLocaleNumberFormatter()
        }
        self._state = StateObject(
            wrappedValue: binding.makeState(formatter: resolvedFormatter, config: config)
        )
    }

    var body: some View {
        let resolvedStyle = resolveThemedColors(style, dark: colorScheme == .dark)
        let focusBinding = focused ?? $localFocused

        NumberInputUITextField(
            state: state,
            binding: binding,
            focused: focusBinding,
            style: resolvedStyle,
            isEnabled: isEnabled,
            leadingAccessory: leadingAccessory,
            onPrevious: onPrevious,
            onNext: onNext
        )
        // Preserve the native field's minimum tap target while allowing Dynamic Type to grow it.
        .frame(minHeight: 44)
        .accessibilityLabel(accessibilityStrings.resolvedLabel(placeholder: state.config.placeholder))
        .accessibilityHint(accessibilityStrings.hint)
        .accessibilityValue(
            state.displayText.isEmpty ? accessibilityStrings.emptyValue : state.displayText
        )
        .onChange(of: binding.external) { external in
            external.synchronize(state)
        }
        .onReceive(state.$phase) { phase in
            guard case .idle = phase else { return }
            binding.publish(value: state.value)
            binding.publish(text: state.rawText)
        }
    }
}

private struct NumberInputConfigurationIdentity: Hashable {
    let significantDigits: Int
    let locale: String
    let allowNegative: Bool
    let placeholder: String
    let useBuiltInKeypad: Bool
    let keypadHaptics: Bool
    let minimumFractionDigits: Int?
    let textBound: Bool

    init(_ config: NumberInputConfig, textBound: Bool) {
        self.significantDigits = config.significantDigits
        self.locale = config.locale
        self.allowNegative = config.allowNegative
        self.placeholder = config.placeholder
        self.useBuiltInKeypad = config.useBuiltInKeypad
        self.keypadHaptics = config.keypadHaptics
        self.minimumFractionDigits = config.minimumFractionDigits
        self.textBound = textBound
    }
}
#endif
