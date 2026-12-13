# Find Phone & Full Sync Debug Findings

Extracted from `Galaxy-Fit3-Plugin_2.2.14.26092941N_apkcube.apk` (`classes3.dex`: `FMDCompanion`, `FindMyDeviceSAPService`, `FMPManager`, `FMPConstants`, `FMPMessageBuilder`), `Payload/Fit3Bridge.app/Fit3Bridge`, `ios_app/Fit3Kit/Sources/Fit3Kit/FindPhoneCodec.swift`, `BandSettingsCodec.swift` (`FindMyBandCodec`), and `ios_app/App/BandManager.swift`.

---

## 1. Why Find Phone Triggered FROM THE WATCH Fails to Ring Our iPhone

### Root Cause — Wrong SAP Service ID (`31` instead of `2`)
In Samsung's `Galaxy-Fit3-Plugin` (`FMDCompanion.kt` / `FindMyDeviceSAPService`), **both** Find My Band (`FMBManager`) and Find My Phone (`FMPManager`) share **SAP Service `2` (`SapService.findMyDevice` / `0x02`)**, differentiated by `SAMessage` `msgId`:

| Direction | Feature | SAP Service | Wire Bytes (`SAMessage`) | Meaning |
| :--- | :--- | :--- | :--- | :--- |
| **Band -> Phone** | Find My Phone | **`2` (`0x02`)** | `0x00 ...` (`msgId = 0`) | `FIND_MY_PHONE_START_ALERT_REQ` — band wants phone to ring! |
| **Phone -> Band** | Find My Phone | **`2` (`0x02`)** | `[0x41, 0x02, 0x00, 0x03, 0x00]` | `FIND_MY_PHONE_START_ALERT_RES` (Result OK = `0x00`, Reason = `0x00`) |
| **Band -> Phone** | Find My Phone | **`2` (`0x02`)** | `0x02 ...` (`msgId = 2`) | `FIND_MY_PHONE_STOP_ALERT_REQ` — band stopped searching for phone |
| **Phone -> Band** | Find My Phone | **`2` (`0x02`)** | `[0x43, 0x02, 0x00, 0x03, 0x00]` | `FIND_MY_PHONE_STOP_ALERT_RES` (Result OK = `0x00`, Reason = `0x00`) |
| **Phone -> Band** | Find My Phone | **`2` (`0x02`)** | `[0x02, 0x02, 0x00, 0x03, 0x00]` | `FIND_MY_PHONE_FOUND_DEVICE_REQ` — user silenced alert on phone |
| **Phone -> Band** | Find My Band | **`2` (`0x02`)** | `[0x03, 0x01, 0xB4, 0x02, 0x00]` | `FIND_MY_BAND_START_ALERT_REQ` (`FindMyBandCodec`, `msgId = 3`) |
| **Phone -> Band** | Find My Band | **`2` (`0x02`)** | `[0x04, 0x03, 0x01]` | `FIND_MY_BAND_STOP_ALERT_REQ` (`FindMyBandCodec`, `msgId = 4`) |

### What Our App Was Doing Wrong (`BandManager.swift:542–564`)
1. `BandManager.swift:554` only listened for Find My Phone events on `case SapService.find:` (**Service `31` / `0x1F`**).
2. `BandManager.swift:542` (`case SapService.findMyDevice:`, **Service `2` / `0x02`**) only checked `FindMyBandCodec.parseStartAlertResponse` (`0x43`) and `msgStopAlert` (`0x04`), **completely dropping** `0x00` (`FIND_MY_PHONE_START_ALERT_REQ`) and `0x02` (`FIND_MY_PHONE_STOP_ALERT_REQ`) from the band!
3. `BandManager.stopFindPhoneAlert()` (`line 784`) sent `FindPhoneCodec.phoneFoundAck` on `SapService.find` (`31`) instead of `SapService.findMyDevice` (`2`).
4. **Audio Session (`FindPhoneAlert.swift`):** `AVAudioSession` is already configured with `.playback` + `.duckOthers` (and `UIBackgroundModes` includes `audio` in `project.yml:58`), so audio playback works even with the mute switch on or in background once Service `2` is wired.

### Required Fix
1. **`Fit3Kit` (`FindPhoneCodec.swift` / `FindMyBandCodec`):**
   - Update `FindPhoneCodec` to target **`SapService.findMyDevice` (`2`)** (while optionally keeping fallback parsing on `SapService.find` `31`):
     - `startAlertResponse(ok: Bool = true)`: `[0x41, 0x02, ok ? 0x00 : 0x01, 0x03, 0x00]`
     - `stopAlertResponse(ok: Bool = true)`: `[0x43, 0x02, ok ? 0x00 : 0x01, 0x03, 0x00]`
     - `phoneFoundRequest`: `[0x02, 0x02, 0x00, 0x03, 0x00]`
     - `parseBandEvent(_:)`: `msgId == 0` (`0x00`) -> `.startFindPhone`; `msgId == 2` (`0x02`) -> `.stopFindPhone` (note: disambiguate `0x43` on Service `2` as `FindMyBandCodec` `msgStartAlert` response vs `0x02`/`0x00` requests from band).
2. **`App` (`BandManager.swift`):**
   - In `case SapService.findMyDevice:` (Service `2`): handle `.startFindPhone` (`0x00`) -> `FindPhoneAlert.shared.start()` + reply `FindPhoneCodec.startAlertResponse()`, and `.stopFindPhone` (`0x02`) -> `FindPhoneAlert.shared.stop()` + reply `FindPhoneCodec.stopAlertResponse()`.
   - In `stopFindPhoneAlert()`: send `FindPhoneCodec.phoneFoundRequest` on **`SapService.findMyDevice` (`2`)**.

---

## 2. Full Sync (`lastSync = 0`) & Band Retention

- **How Full Sync works (`HealthCodec.swift:224-232`, `BandHealthStore.swift`):**
  - Sending `lastSync = 0` (`1990-01-01 00:00:00 UTC`) in Field `0x04` with `endTime = modenSeconds(from: Date())` in Field `0x06` requests **all** health records currently stored on the band.
  - The Galaxy Fit3 internal ring buffer retains roughly **7–14 days** of detailed/hourly sensor records (steps, HR, SpO2, stress, sleep, workouts) and up to ~30 days of daily summaries.
  - `BandHealthStore` merges all returned records into `BandHealthHistory.json`, which persists **60 days** locally.
