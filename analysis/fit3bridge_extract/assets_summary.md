# Fit3Bridge Assets & Resources Summary

Inspected from `Payload/Fit3Bridge.app` (`com.fit3bridge.app`, v2.0.0 build 83, `UIBackgroundModes`: `bluetooth-central`, `location`).

---

## 1. Audio (`find-phone.wav`)
- **Path**: `Payload/Fit3Bridge.app/find-phone.wav`
- **Size**: 740,924 bytes
- **Format**: PCM WAV, 1 channel (mono), 16-bit signed, 44,100 Hz
- **Duration**: 8.40 seconds (370,440 frames)
- **Usage**: Played by `FindPhoneAlert` when the Galaxy Fit3 triggers "Find My Phone".

---

## 2. Asset Catalog (`Assets.car`) & App Icons
- **Path**: `Payload/Fit3Bridge.app/Assets.car` (906,520 bytes, `BOMStore` compiled asset catalog)
- **Standalone Icons**: `AppIcon60x60@2x.png` (4,771 B), `AppIcon76x76@2x~ipad.png` (6,892 B)
- **Compiled Asset Tokens Observed**:
  - **App Icons & Launch**: `AppIcon`, `AppIcon3D` (`icon-light.png`, `icon-dark.png`, `icon-tinted.png`), `AccentColor`, `LaunchBackground`
  - **Brand Palette & Glyphs**: `BrandPrimary`, `BrandAccent`, `BrandBackground`, `BrandDeep`, `BrandSoft`, `BrandSurface`, `BrandHeroTop`, `BrandHeroBottom`, `BrandGlyph` (`-light`, `-dark`), `BrandGlyphWhite` (`-light`)
  - **Band Notification App Icons**: `BandIcon-facebook`, `BandIcon-gmail`, `BandIcon-instagram`, `BandIcon-kakaotalk`, `BandIcon-line`, `BandIcon-messenger`, `BandIcon-snapchat`, `BandIcon-telegram`, `BandIcon-viber`, `BandIcon-whatsapp`, `BandIcon-x`

---

## 3. App Intents (`Metadata.appintents`)
- **Path**: `Payload/Fit3Bridge.app/Metadata.appintents/`
- **`version.json`** (51 B): `{"toolsVersion": "27B52", "version": "3.0"}`
- **`extract.actionsdata`** (10,730 B, JSON): Defines 4 App Intents actions:
  1. `BandDoNotDisturbIntent`
  2. `BandFocusFilter`
  3. `SendToBandIntent` (used by iOS Shortcuts notification forwarding)
  4. `WorkoutPauseIntent` (used by Workout Live Activity)

---

## 4. Widget & Live Activity Extension (`PlugIns/Fit3Widget.appex`)
- **Bundle ID**: `com.fit3bridge.app.widget` (`CFBundleDisplayName`: `Fit3`, `NSExtensionPointIdentifier`: `com.apple.widgetkit-extension`)
- **Binary**: `Fit3Widget` (294,144 bytes, arm64 Mach-O)
- **App Group**: `group.com.fit3bridge.app` (shared `WidgetSnapshot` / `widgetSnapshot.v1` containing `steps`, `battery`, `connected`, `lastSync`, `distanceKm`, `kcal`, `heartRate`, `sleepMinutes`, `basicMode`, `savedAt`)
- **Views & Intents**:
  - `Fit3Bundle` -> `Fit3Widget` (`Fit3WidgetView`): displays daily steps, connection state, and band status.
  - `WorkoutLiveActivity` (`WorkoutActivityAttributes`, `WorkoutActivityParts`, `WorkoutLockScreenView`, `WorkoutPauseIntent`): Live Activity / Lock Screen workout tracker with pause/resume.
- **Resources**:
  - `Assets.car` (222,120 bytes)
  - `Metadata.appintents/` (`extract.actionsdata` 1,696 B, `version.json` 51 B)
  - 22 localizations (`ar`, `da`, `de`, `en`, `es`, `fr`, `he`, `id`, `it`, `ja`, `ko`, `ms`, `nl`, `pl`, `pt-BR`, `ru`, `th`, `tr`, `uk`, `vi`, `zh-Hans`, `zh-Hant`)

---

## 5. Main App Localizations
- 22 `.lproj` directories matching the widget extension, including `en.lproj/Ejercicios.strings` (120 keys: 102 `ej.<id>` workout names + 18 `sec.<category>` section names, extracted to `analysis/fit3bridge_extract/workouts.json`).
