# Sleep Sync Debug, Watch Faces UI & Band Language Findings

Comparison of `ios_app/Fit3Kit/Sources/Fit3Kit/HealthCodec.swift`, `SetupCodecs.swift`, `ios_app/App/BandHealthStore.swift`, and `BandManager.swift` against `Payload/Fit3Bridge.app/Fit3Bridge`, `en.lproj/Localizable.strings`, and `reference_repos/Fit3-App/`.

---

## 1. Why Sleep STILL Didn't Sync & Band Shows "Connect to your phone to get sleep records"

Two critical wire-level bugs in `ios_app/Fit3Kit/Sources/Fit3Kit/HealthCodec.swift` prevent the Fit3 from sending sleep/health records and prevent `Fit3Kit` from decoding sleep stages (`tag 17`):

### Bug A — `deviceInfoBlock(lastSync:)` Sets Field `0x06` (End Time) to `0` (`1990-01-01`)
In `ios_app/Fit3Kit/Sources/Fit3Kit/HealthCodec.swift` (lines 224–229):
```swift
private static func deviceInfoBlock(lastSync: UInt32) -> [UInt8] {
    let body: [UInt8] = [0x01, 0x00, 0x02, 0x00, 0x00, 0x03, 0x04, 0x33, 0x04]
        + SAMessage.le(lastSync)
        + [0x05, 0, 0, 0, 0, 0x06, 0, 0, 0, 0, 0x07, 0x01]
    return [0x05, UInt8(body.count)] + body
}
```
Compare with `reference_repos/Fit3-App/.../Fit3HealthCodec.kt` (`requestData`, lines 126–138):
- **Field `0x04` (`4`)**: start time (`0` for full exchange, or `lastSync` Moden seconds)
- **Field `0x05` (`5`)**: `0`
- **Field `0x06` (`6`)**: **end time = `modenSeconds(now)`**, NOT `0`!

Because `HealthCodec.swift` hardcoded Field `0x06` to `[0, 0, 0, 0]` (`1990-01-01 00:00:00 UTC`), every `REQUEST_DATA` (`0x03`), `REQUEST_DATA_RES` (`0x43`), `SYNC_DATA` (`0x82`), and `SYNC_DATA_ACK` (`0x42`) asked the band for records in `[lastSync .. 1990-01-01]` — an empty/inverted time range. As a result, the band never sends sleep or workout records and keeps showing *"Connect to your phone to get sleep records."*

**Fix (`HealthCodec.swift`):**
- Pass `endTime: UInt32 = modenSeconds(Date())` (or `now`) into `deviceInfoBlock(lastSync:endTime:)`:
  - Field `0x04`: `SAMessage.le(lastSync)` (`0` on full sync)
  - Field `0x05`: `[0x05, 0, 0, 0, 0]`
  - Field `0x06`: `SAMessage.le(endTime)` (`modenSeconds(now)`)
- Also in `capabilityResponse()` (`0xE0`): echo the band's `0xE0 <seqLo> <seqHi>` sequence number from the `0xA0` request if present, and in `buildSyncAck(seq:...)` (`0x42`): `Fit3HealthCodec.kt:345-353` uses `[0x42, 0x02, 0xE0, seqLo, seqHi, 0x04, 0x02, 0x01, 0x01]` (`syncDataSuccessResponse`).

### Bug B — `tag 17` (`DATA_SLEEP_STAGE`) Is NOT Length-Prefixed!
In `ios_app/Fit3Kit/Sources/Fit3Kit/HealthCodec.swift` (lines 368–383):
`tag == 17` was placed inside the `readU32(bytes, i + 1)` length-prefixed branch (`[hasNext(1), len(u32 LE), payload(len)]`).

In `reference_repos/Fit3-App/.../Fit3Sleep.kt` (lines 34–60):
> `Samsung sleep (16) and eight-field, non-length-prefixed sleep stages (17).`

**Actual `tag 17` wire layout:**
Each stage entry has **no 4-byte length prefix** — it is `more (1 byte: 0 or 1)` followed immediately by **8 inline TLV fields**:
- `1`: `start` (4B u32 LE Moden seconds)
- `2`: `end` (4B u32 LE Moden seconds)
- `3`, `5`, `151`, `153`: 4B each (skip)
- `82`: `stageKind` (4B u32 LE: `40001` = Awake, `40002` = Light, `40003` = Deep, `40004` = REM)
- `85`: `sleepId` (16B UUID)

Because `HealthCodec.swift` calls `readU32(bytes, i + 1)` on `tag 17`, it misreads the first TLV tag (`0x01`) + 3 bytes of timestamp as a huge length `n`, fails `guard i + n <= bytes.count`, and drops all sleep stages!

**Fix (`HealthCodec.swift`):**
- Give `tag == 17` its own non-length-prefixed parser loop matching `Fit3Sleep.parseStages` (`more (1B)` + 8 inline fields: `1, 2, 3, 5, 82, 151, 153` = 4B; `85` = 16B; stop when `more == 0`).

---

## 2. Watch Faces UI & Color Support in `Fit3Bridge`

From `Payload/Fit3Bridge.app/Fit3Bridge` (`0x100054e28..0x100058500`) and `en.lproj/Localizable.strings`:
- **How Fit3 stores faces & colors:**
  - `allFacesInfoRequest` (`0x00` -> `0xC0`) returns `maximum` slots and the currently installed `(wireId, sampler)` entries on the band.
  - `sampler` (`0x1D` = 29) is the color/style index. Some faces on the band have multiple saved `(wireId, sampler)` entries or support switching `sampler` (`0...9`), while others only have a single style (`sampler`).
  - Built-in face names in `Fit3Bridge` include `Digital dinámico` (`28`), `Barras informativas` (`46`, `79`), `Recuento de pasos` (`106`), and assets use `face-%03d-%d` (`id` + `sampler`).
- **How `Fit3Bridge` designs the Watch Faces UI:**
  - Groups/lists the faces already installed on the band (`"Choose from the watch faces already on your Fit3. New watch faces can't be installed from the iPhone."`).
  - Displays each watch face as a clean card/row showing its name (or `"Watch face <id>"`), active checkmark badge, and its `"Color <sampler>"` label/pill when multiple color variants exist.
  - Notes that the Fit3 stores up to `maximum` watch faces + colors (`"Your Fit3 already stores the maximum of %lld watch faces and colors"`).
  - Does **not** show a generic 0–9 color bar at the top for faces that don't have saved/known color variants; instead, each installed `(wireId, sampler)` entry returned by the band is directly selectable (and tapping it sends `WatchFaceCodec.setCurrentFaceRequest(id: face.wireId, sampler: face.sampler)`).

---

## 3. Watch Language Setting (`SapService.settings` = `11`)

- **Protocol & Codec (already in `Fit3Kit`!):**
  - `SetupCodecs.swift`:
    - `SettingsCodec.languagePacket(localeId: Int)` -> `SAMessage.fixedRequest(1, SAMessage.shortParam(4, localeId))` (`[0x01, 0x04, lo, hi]`) sent on **`SapService.settings` (`11` / `0x0B`)**.
    - `BandLanguages.ids: [String: Int]` already contains all **68 Samsung LocaleUtils IDs** (e.g. `"en": 13`, `"en-US": 100`, `"es-ES": 14`, `"ru": 57`, `"ar": 0`, `"zh-CN": 96`, etc.) and `BandLanguages.localeId(forLanguageTag:)`.
- **Current Gap in `ios_app/App/`:**
  - `BandManager.swift` (lines 676, 888–889) currently hardcodes `Locale.preferredLanguages.first ?? "en"` — there is **no user-facing Band Language picker**!
  - `Fit3Bridge` provides `"Band language"` (`bandLanguageOverride` in `UserDefaults`, defaulting to `"Automatic (match app)"`) with the explanation: *"The band uses this language even if the app or your iPhone is set to another one."*
  - Adding a `bandLanguageTag` setting (`"auto"` or any key from `BandLanguages.ids`) in `BandManager` + a Picker in `BandControlsView` that immediately sends `SettingsCodec.languagePacket(localeId:)` on `SapService.settings` will let the user change the Fit3's language anytime.
