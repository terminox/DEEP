# Patches to DialKit

Source: https://github.com/mikelikesdesign/dialkit-ios at 8a6f72d. Prototype tooling only; it must not reach `dev`.

- `Sources/DialKit/DialPanelView.swift`: the full-screen layer behind the drawer no longer takes touches or dismisses it, so the app stays touchable while the panel is open. The drawer closes by its handle.
- `Package.swift`: test targets dropped (tests not vendored).
