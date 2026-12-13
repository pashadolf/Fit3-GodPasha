# Release 2 Redesign Findings: WatchFaces & Remote Camera

Extracted from `ios_app/Fit3Kit/Sources/Fit3Kit/WatchFaceCodec.swift`, `RemoteCameraCodec.swift`, `ios_app/App/BandManager.swift`, `ContentView.swift`, `Payload/Fit3Bridge.app/Fit3Bridge`, `Payload/Fit3Bridge.app/Assets.car`, and `Galaxy-Fit3-Plugin_2.2.14.26092941N_apkcube.apk`.

---

## 1. WatchFaces: Order, Color Variants & Preview Thumbnails

### A. Why `WatchFacesView` Collapses / Fires the First Color Variant
In `ios_app/Fit3Kit/Sources/Fit3Kit/WatchFaceCodec.swift` (lines 11–16):
```swift
public struct Face: Equatable, Identifiable, Sendable {
    public let id: Int          // full id (may be > 255, from the wf_name-NNNNN name)
    public let wireId: Int      // low byte the band uses on the wire
    public let sampler: Int     // style / color index
```
**Bug:** `Face` conforms to `Identifiable` using `public let id: Int` (the watch face ID), **NOT** a composite key of `(id, sampler)`!
When the band has multiple color variants of the same watch face installed (e.g., `(wireId: 79, sampler: 0)` and `(wireId: 79, sampler: 2)`), both `Face` entries have the **exact same `id == 79`**.
In `ContentView.swift:727`, `ForEach(band.faces)` uses `Face.id`, which causes SwiftUI `List` to collide rows with duplicate IDs (collapsing or firing the first matching item's action).

**Fix:**
- Add a unique `Identifiable` identifier to `WatchFaceCodec.Face`, e.g.:
  `public var listId: String { "\(id)-\(wireId)-\(sampler)" }` (or make `id` unique / use `ForEach(band.faces, id: \.listId)`).
- Keep `band.faces` in the exact order returned by `allFacesInfoRequest` (`0x00` -> `0xC0`), and when tapped, send `WatchFaceCodec.setCurrentFaceRequest(id: face.wireId, sampler: face.sampler)` for that exact `(wireId, sampler)`.

### B. WatchFace Preview Thumbnails Available for Extraction
Both `Payload/Fit3Bridge.app/Assets.car` and `Galaxy-Fit3-Plugin_2.2.14.26092941N_apkcube.apk` contain the exact same **27 watch face thumbnails** for the 6 preloaded Fit3 watch faces, plus `PreloadBandFaceList.json` metadata!

- **APK Path Pattern:** `assets/watchface/SM_R390/SM-R390_<id>_256x402/thumbnailPics-402x256/SM-R390_<id>_2_<sampler>.png`
- **APK Metadata:** `assets/watchface/category/PreloadBandFaceList.json` (and per-face `info.json`)
- **All 6 Watch Face IDs & 27 Color Variants:**
  | WatchFace ID (`wireId`) | Name (`PreloadBandFaceList.json`) | Sampler Variants (`0..N`) | APK Thumbnail Files |
  | :--- | :--- | :--- | :--- |
  | `22` (`00022`) | Dynamic digital | `0, 1, 2` (3) | `SM-R390_00022_2_0.png` .. `_2.png` |
  | `28` (`00028`) | *(Preloaded 28)* | `0, 1, 2, 3` (4) | `SM-R390_00028_2_0.png` .. `_3.png` |
  | `46` (`00046`) | *(Preloaded 46)* | `0, 1, 2, 3` (4) | `SM-R390_00046_2_0.png` .. `_3.png` |
  | `79` (`00079`) | *(Preloaded 79)* | `0, 1, 2, 3, 4, 5` (6) | `SM-R390_00079_2_0.png` .. `_5.png` |
  | `106` (`00106`) | *(Preloaded 106)* | `0, 1, 2, 3` (4) | `SM-R390_00106_2_0.png` .. `_3.png` |
  | `108` (`00108`) | *(Preloaded 108)* | `0, 1, 2, 3, 4, 5` (6) | `SM-R390_00108_2_0.png` .. `_5.png` |

*(No additional watchface thumbnails exist in `res/drawable*` of the APK.)*
We can extract those 27 PNGs from the APK into `ios_app/App/Resources/WatchFaces/face-<id>-<sampler>.png` (matching `Fit3Bridge`'s `face-%03d-%d` naming) and display them in `WatchFacesView`!

---

## 2. Remote Camera (`SapService.remoteCamera` = `23` / `0x17`) Auto-Off Root Cause

From `Galaxy-Fit3-Plugin_2.2.14.26092941N_apkcube.apk` (`classes3.dex`: `CCConstant`, `CCPacketParser`, `CCSAMessageDataPacketConstructor`) and `Payload/Fit3Bridge.app/Fit3Bridge` (`0x1001c2600..0x1001c2b00`):

### What Our App Currently Does Wrong
1. **`RemoteCameraCodec.setCameraActive(_ active: Bool)` sends `[0x00, active ? 0x01 : 0x00]`:**
   - In Samsung's `CCSAPService` (`0x17`), `msgId = 0` (`0x00`) is **`MSG_ID_LAB_CC_CAMERA_CAPABILITY_INFO`** (`constructCCCapabilityInfoReqPackage`, takes **no** parameter — just `[0x00]`), NOT camera open/close!
   - Opening/closing the Remote Camera UI on the band is **`msgId = 5`** (`MSG_ID_LAB_CC_VISIBILITY_INFO` = `0x05`) with `PARAM_NAME_LAB_CC_VISIBILITY = 5` (`0x05`):
     - **Show camera UI on band:** `[0x05, 0x05, 0x01]`
     - **Hide camera UI on band:** `[0x05, 0x05, 0x00]`
2. **Missing Band -> Phone Request & Exit Handlers in `RemoteCameraCodec.parse(_:)`:**
   - **`0x00` / `0x40` (`MSG_ID_LAB_CC_CAMERA_CAPABILITY_INFO`)**: `RemoteCameraCodec` returns `.uiAccepted` for *any* `[0x40, 0x07, ...]`, without checking the capability/value byte.
   - **`0x01` (`MSG_ID_LAB_CC_LAUNCH_CAMERA_INFO`)**: Band asks phone to launch camera; phone must reply `[0x41, 0x03, 0x01]` (`PARAM_NAME_LAB_CC_CAMERA_LAUNCH = 3`).
   - **`0x02` (`MSG_ID_LAB_CC_TAKE_SHOT_INFO`)**: Band triggers shutter; phone must reply `[0x42, 0x01, 0x01]` (`PARAM_NAME_LAB_CC_TAKE_SHOT = 1`).
   - **`0x06` (`MSG_ID_LAB_CC_EXIT_CAMERA_INFO`)**: Band notifies phone that the user/timeout exited Camera on the band; phone must reply `[0x46, 0x06, 0x01]` (`PARAM_NAME_LAB_CC_CAMERA_EXIT = 6`) and set `remoteCameraActive = false`.
   - **`0x44` / `0x45`**: Band responses to `MSG_ID_LAB_CC_STATUS_INFO` (`0x04`) and `MSG_ID_LAB_CC_VISIBILITY_INFO` (`0x05`). (In `Fit3Bridge`, `0x44`/`0x45` with `0x01`/`0x02` triggers `"📷 la banda pide foto"`.)
