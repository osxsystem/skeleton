# NumberInputKit

NumberInputKit is a pure-Swift numeric input for SwiftUI and UIKit.
It provides live locale-aware grouping, a fraction cap with an optional minimum width, optional negative values, a binding to a `Double` or to exact decimal text, a system decimal keyboard, and an opt-in built-in keypad.

| | |
|---|---|
| **Platforms** | iOS 15+; macOS 12+ for platform-free logic and tests |
| **Package** | `NumberInputKit` through SwiftPM |
| **Distribution** | Git URL or local path |
| **License** | MIT |
| **Release process** | [`RELEASING.md`](./RELEASING.md) |
| **2.4.0 notes** | [`docs/release-notes-2.4.0.md`](./docs/release-notes-2.4.0.md) |

The package has no Kotlin, Kotlin/Native, or SkeletonKit dependency.
The Android counterpart ships separately as the [`:number-input`](../../number-input/) library.

## Install

### Git URL

NumberInputKit is published to a standalone repository through `git subtree split`.
Consumers use that repository because SwiftPM requires `Package.swift` at the dependency root.

```swift
// Package.swift
dependencies: [
    .package(url: "https://github.com/osxsystem/NumberInputKit.git", from: "2.5.0")
],
targets: [
    .target(
        name: "MyApp",
        dependencies: [
            .product(name: "NumberInputKit", package: "NumberInputKit")
        ]
    )
]
```

In Xcode, select **File > Add Package Dependencies**, enter the repository URL, select the version range, and add `NumberInputKit` to the application target.

### Local path

The skeleton iOS application consumes the package from this monorepo:

```swift
.package(path: "../swift-package/NumberInputKit")
```

## Use the system keyboard

The system decimal keyboard is the default.
It retains native paste, dictation, and accessibility behavior.

```swift
import NumberInputKit
import SwiftUI

struct AmountEntry: View {
    @State private var amount: Double?

    var body: some View {
        NumberInputField(
            value: $amount,
            config: NumberInputConfig(
                significantDigits: 2,
                locale: "en-US",
                allowNegative: true,
                placeholder: "Amount"
            )
        )
    }
}
```

`value` changes after each accepted edit and again when Clear or the sign control changes the value.
The field applies fixed fractional digits when editing ends.
External binding changes update an idle field but do not replace an edit in progress.

## Bind exact decimal text

Bind `text` instead of `value` when the number is stored as an exact decimal, such as a price.
A `Double` holds about 15 significant digits, so a value-bound field turns `999999999999.999999` into `1000000000000.000000` when editing ends.
A text-bound field never sends the typed text through a `Double`.

```swift
struct UnitCostEntry: View {
    @State private var unitCost = "2.5"

    var body: some View {
        NumberInputField(
            text: $unitCost,
            config: NumberInputConfig(
                significantDigits: 6,
                locale: "en-US",
                allowNegative: false,
                minimumFractionDigits: 2
            )
        )
    }
}
// Done leaves "2.50"; "999999999999.999999" and "0.0825" stay exactly as typed.
```

The text is canonical: no grouping, and the locale's decimal separator.
`text` changes after each accepted edit and again when editing ends.
Ending an edit drops a trailing separator (`12.` becomes `12`), adds a leading zero (`.5` becomes `0.5`), pads the fraction to `minimumFractionDigits`, and keeps every typed digit.

The bound text opens as given, even with more fraction digits than `significantDigits` allows.
The cap applies to keystrokes, so a further digit is refused and deleting still works.
A minus is accepted only as the first character and only when `allowNegative` is `true`; deleting characters is always accepted, so a negative seed in an unsigned field can still be erased.
Grouping while typing, the decimal-key translation, and paste resolution work as in the value-bound field.
To hold the state yourself, create `NumberInputState(initialText:config:)` and push parent changes with `syncExternalText(_:)`.

## Opt in to the built-in keypad

Set `useBuiltInKeypad` to `true` for the package keypad.
The keypad replaces the system keyboard and shows the field locale's decimal separator.

```swift
NumberInputField(
    value: $amount,
    config: NumberInputConfig(
        significantDigits: 2,
        locale: "vi-VN",
        allowNegative: true,
        placeholder: "Số tiền",
        useBuiltInKeypad: true,
        keypadHaptics: true
    ),
    style: NumberInputStyle(
        textColor: .primary,
        textAlign: .right,
        borderColor: .clear,
        borderWidth: 0,
        toolbar: NumberInputToolbarStyle(doneLabel: "Xong"),
        keypad: NumberInputKeypadStyle()
    )
)
```

The built-in keypad provides:

- Locale-specific decimal labels and integer-only input when `significantDigits` is `0`.
- Clear, optional sign, and Done actions.
- Optional Previous and Next actions through `onPrevious` and `onNext`.
- A 400 ms held-backspace delay followed by an 80 ms repeat interval.
- Light haptics for accepted key presses when `keypadHaptics` is enabled.
- Stable accessibility identifiers through `NumberInputTags`.

`leadingAccessory` adds SwiftUI content to the built-in-keypad toolbar.
The system-keyboard toolbar stays native and ignores this content.

## Configure formatting and style

`NumberInputConfig` owns behavior:

- `significantDigits`: the most fractional digits in `0...9`; `0` disables decimals. A value-bound field also formats to this width, rounded half-to-even.
- `minimumFractionDigits`: the fewest fractional digits a commit leaves, in `0...significantDigits`. With `significantDigits` 6 and a minimum of 2, `2.5` commits as `2.50` instead of `2.500000`. A value-bound field trims its formatter's trailing zeros down to the minimum; a text-bound field pads the typed text up to it. `nil`, the default, keeps the fixed width of `significantDigits`.
- `locale`: BCP-47 locale identifier used for parsing and separators.
- `allowNegative`: controls negative input and sign-control visibility.
- `placeholder`: text shown for an empty value.
- `useBuiltInKeypad`: defaults to `false`.
- `keypadHaptics`: defaults to `true` and applies only to the built-in keypad.

VoiceOver copy is intentionally separate from the field-for-field Compose configuration.
Pass a localized `NumberInputAccessibilityStrings` value to `NumberInputField` to override the field label, hint, and empty-value announcement.
English defaults preserve existing call sites.

`NumberInputStyle` owns field, toolbar, and keypad appearance.
Use `NumberInputToolbarStyle`, `NumberInputToolbarActionStyle`, `NumberInputKeypadStyle`, and `NumberInputKeyStyle` for component-level overrides.
Unset keypad and toolbar colors resolve for light or dark appearance.

## Public types

- `NumberInputField` renders the iOS field, bound to `value: Binding<Double?>` or `text: Binding<String>`.
- `NumberInputConfig` defines input behavior.
- `NumberInputAccessibilityStrings` defines localizable VoiceOver copy without changing the parity configuration.
- `NumberInputStyle` and its nested style types define appearance.
- `NumberInputState` exposes the synchronous input state machine for direct use and tests.
- `LocaleNumberFormatter`, `IosLocaleNumberFormatter`, and `newLocaleNumberFormatter()` provide locale formatting.
- `NumberInputTags` defines stable accessibility identifiers.

## Platform differences

| Capability | iOS 15+ | macOS 12+ |
|---|---|---|
| `NumberInputField` | SwiftUI field backed by `UITextField` | Unavailable |
| System decimal keyboard | Default | Unavailable |
| Built-in keypad and toolbar | Opt-in `UITextField.inputView` | Unavailable |
| UIKit keyboard animation and content avoidance | Native UIKit behavior | Unavailable |
| Formatting and `NumberInputState` tests | Supported | Supported |

The macOS declaration lets `swift test` build the platform-free formatter, state, style, and rule tests on a development Mac.
It does not provide a macOS input field.

## Test

Run platform-free tests on macOS:

```sh
cd swift-package/NumberInputKit
swift test
```

Run UIKit tests on an installed iOS simulator:

```sh
cd swift-package/NumberInputKit
xcodebuild test \
  -scheme NumberInputKit \
  -destination 'platform=iOS Simulator,name=14 Pro,OS=18.6'
```

Use `xcrun simctl list devices available` and replace the example name and OS when the local simulator differs.

See the [2.4.0 release notes](./docs/release-notes-2.4.0.md) for migration steps and the release boundary.
