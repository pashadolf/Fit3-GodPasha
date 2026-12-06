# Fit3Bridge Sleep, Auto-Workout & WatchFace Color Findings

Comparison of `Payload/Fit3Bridge.app/Fit3Bridge` with `ios_app/Fit3Kit/Sources/Fit3Kit/HealthCodec.swift`, `WatchFaceCodec.swift`, `ios_app/App/BandHealthStore.swift`, and `ios_app/App/BandManager.swift`.

---

## 1. Why Sync Returned `0 steps, 0 HR, 0 workouts` and `No sleep data yet`

### Root Cause A — `lastSyncModen` Advances to `Date()` on Every Sync (`BandHealthStore.swift:253`)
In `BandHealthStore.applySyncResult(_:)`:
```swift
let now = Date()
lastSyncDate = now
lastSyncModen = HealthCodec.modenSeconds(from: now)
```
`lastSyncModen` is persisted in `UserDefaults` (`"health.lastSyncModen"`) and sent in `deviceInfoBlock(lastSync:)` inside:
- `HealthCodec.buildRequestData(seq:lastSync:)` (`0x03`)
- `HealthCodec.buildRequestDataResponse(seq:lastSync:)` (`0x43`)
- `HealthCodec.buildMobileSyncData(seq:lastSync:)` (`0x82`)
- `HealthCodec.buildSyncAck(seq:lastSync:)` (`0x42`)

**Impact:** Even when the band returns `0` records (or before `capabilityDone` / before sleep or auto-workout records are flushed), `lastSyncModen` is overwritten with `now`. On every subsequent sync, the band filters out all records with timestamps `<= lastSyncModen`, returning **0 steps, 0 HR, 0 workouts, 0 sleep**.

**Fix:**
1. Only advance `lastSyncModen` to the **latest record timestamp actually received** (e.g. `maxTimestamp`), NEVER to `Date()` when `parsed` is empty.
2. Add a **"Full Sync (Reset Sync Cursor)"** option (or pass `lastSync = 0` / `now - 7 days` when `lastSyncModen == 0` or on user-triggered full sync) so previously recorded sleep and auto-workouts can be pulled.
3. In `BandHealthStore.startSync(send:)`, if `!capabilityDone`, wait for `0xA0` -> `0xE0` capability handshake before sending `buildRequestData` (currently it sends `buildRequestData` immediately AND again 0.4s later).

---

### Root Cause B — Sleep & Sleep Stages (`tag 16` & `tag 17`) Dropped by `HealthCodec.swift`
In `Fit3Bridge` (`0x100048800..0x100048d00`), `SYNC_DATA` (`0x82`) explicitly decodes both `tag 16` (`0x10` sleep summary) and `tag 17` (`0x11` `"etapas de sueño: "` — sleep stages).

In `ios_app/Fit3Kit/Sources/Fit3Kit/HealthCodec.swift`:
1. **`tag 17` (`FeatureDataType.sleepStage`) is NOT handled in `parseSyncMessage(_:)` (line 329):**
   - When the band sends `tag 17` in `SYNC_DATA`, `parseSyncMessage(_:)` hits `else { break }` at line 345 and **aborts parsing the rest of the `SYNC_DATA` payload** (dropping `tag 17` AND any subsequent tags like workouts!).
2. **`parseSleepRecord(_:)` has `default: return nil` (line 436):**
   - Currently only accepts tags `1, 2, 3, 5, 83, 117, 151, 153`. Any additional TLV field in a Fit3 sleep record (e.g. stage durations, sleep score, timezone, REM/light/deep/awake seconds) causes `parseSleepRecord` to return `nil` and discard the entire sleep session.
3. **"Connect to your phone to get sleep records" on Fit3:**
   - The band keeps sleep records buffered until a full `0xA0` -> `0xE0`, `0x03`/`0x43`, `0x82`/`0x42` sync cycle completes with a `lastSync` older than the sleep record's timestamp.

**Fix:**
- Handle `tag == 17` (`sleepStage`) in `parseSyncMessage(_:)` (extracting stage type/durations or merging `deepMinutes`, `lightMinutes`, `remMinutes`, `awakeMinutes` into `SleepSession`).
- Replace `default: return nil` in `parseSleepRecord(_:)` and `parseSyncMessage(_:)` with safe TLV skipping (or at minimum skip unknown 4-byte / length-prefixed fields instead of failing the whole record/message).

---

### Root Cause C — Auto-Tracked Workouts (`tag 12` / `tag 27` / `tag 128`) Dropped by `HealthCodec.swift`
In `HealthCodec.parseWorkoutRecord(_:)` (lines 507–543):
- Currently only accepts tags `1, 2, 3, 5, 16, 17, 64, 65, 66, 67, 151, 153` and has **`default: return nil` (line 537)**.
- Auto-tracked workouts (`tag 12` `exerciseAuto`) and newer Fit3 workouts (`tag 128` `exerciseNew`) include additional TLV tags (e.g. HR min/max/mean, auto-detect metadata, active duration, pauses, steps). Any extra tag causes `parseWorkoutRecord` to return `nil` and silently drop the workout.

**Fix:**
- In `parseWorkoutRecord(_:)` and `parseSyncMessage(_:)`, log/skip unknown TLV tags safely instead of returning `nil` or `break`ing out of `parseSyncMessage`.

---

## 2. Watch Faces & Color Customization (SAP Service `06` / `0x06`)

### Protocol Details (`Fit3Bridge` `0x100056500..0x100058500`)
On Galaxy Fit3, watch face **accent color / style** is controlled by the `sampler` field (`0x1D` = decimal `29`), NOT a separate RGB command:

| Command / Opcode | Direction | Wire Payload | Response | Meaning |
| :--- | :--- | :--- | :--- | :--- |
| `0x00` | Phone -> Band | `[0x00]` | `0xC0 ...` | All faces info (`maximum` slots, `currentId`, `faces`) |
| `0x01` | Phone -> Band | `[0x01]` | `0x41 0x03 <count> ...` | Installed faces list |
| `0x02` | Phone -> Band | `[0x02]` | `0x42 0x04 <id> 0x1D <sampler>` | Query current face & color (`sampler`) |
| `0x03` | Phone -> Band | `[0x03, 0x04, <id>, 0x1D, <sampler>]` | `0x43 0x04 <id> 0x1D <sampler>` | **Switch watch face AND/OR color (`sampler` 0..9)** |
| `0x05` | Phone -> Band | `[0x05, 0x04, <id>, 0x1D, <sampler>]` | `0x45 ...` | Delete a saved `(id, sampler)` color slot (`"quitar carátula"`) |
| `0x0A` | Phone -> Band | `[0x0A, ...]` | `0x4A ...` | Reorder faces (`"carátulas: orden confirmado"`) |

### Key Observations from `Fit3Bridge`
- Each `(wireId, sampler)` pair is stored as a saved slot on the band (up to `maximum` slots; `face-%03d-%d`).
- `WatchFaceCodec.setCurrentFaceRequest(id: face.wireId, sampler: colorIndex)` **already encodes `[0x03, 0x04, UInt8(id), 0x1d, UInt8(sampler)]`** for `sampler in 0...9`!
- **Why color customization isn't available in our UI yet:**
  1. `BandManager.selectWatchFace(_:)` always passes `face.sampler` (keeping the existing color).
  2. `WatchFaceCodec` doesn't yet have `deleteFaceRequest(id:sampler:)` (`[0x05, 0x04, UInt8(id), 0x1d, UInt8(sampler)]`) or `parseDeleteResponse(_:)` (`0x45`).
  3. The UI in `BandControlsView` / `ContentView` has no color/style (`sampler` `0...9`) picker for the selected watch face.
