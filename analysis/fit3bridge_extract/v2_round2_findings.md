# Release 2 Round 2 Findings: WatchFace Thumbnails & Test Notification Race

---

## 1. Why Only ~2 WatchFaces Show Preview Images

### Root Cause
1. **Only 6 Preloaded WatchFace IDs Have Thumbnails in Both Samsung's APK & `Fit3Bridge.app/Assets.car`:**
   - Inspected `Galaxy-Fit3-Plugin_2.2.14.26092941N_apkcube.apk` (`assets/watchface/SM_R390/` and `assets/watchface/category/PreloadBandFaceList.json`) and `Payload/Fit3Bridge.app/Assets.car`.
   - **Both** only ship **27 thumbnails** covering **6 specific watchface IDs**:
     - `22` (`00022`): Dynamic digital (`samplers 0, 1, 2`)
     - `28` (`00028`): Info brick (`samplers 0, 1, 2, 3`)
     - `46` (`00046`): Minimalist (`samplers 0, 1, 2, 3`)
     - `79` (`00079`): Step streak (`samplers 0, 1, 2, 3, 4, 5`)
     - `106` (`00106`): Fitness pro 3 (`samplers 0, 1, 2, 3`)
     - `108` (`00108`): Step Count (`samplers 0, 1, 2, 3, 4, 5`)
     - *(ID `254` Photos has `info.json` only, no `thumbnailPics`.)*
   - No other watchface PNGs exist in `res/drawable*` or `Assets.car`. Any other watchface installed on the band (different preloaded IDs or Galaxy Store faces) has **no bundled PNG**, so `WatchFaceThumbnailView` falls back to the generic `applewatch.watchface` SF Symbol.
2. **Additional Lookup Gaps in `WatchFaceThumbnailView` (`ContentView.swift:579, 639–650`):**
   - `WatchFaceThumbnailView(faceId: face.id, sampler: face.sampler)` passes `face.id` instead of trying `face.wireId` as fallback (if `face.id > 255` from `wf_name-NNNNN`).
   - If the exact `sampler` PNG isn't found, it doesn't fall back to `sampler == 0` (`wf_%05d_0.png`).

### Recommended Fix (`ui-dev`)
1. In `WatchFaceThumbnailView.loadThumbnail()`, try:
   - `wf_%05d_%d` with `(face.id, sampler)`, then `(face.wireId, sampler)`, then `(face.wireId, 0)`.
2. When no PNG exists, render a **rich styled mini Fit3 watch-face preview** (dark rounded bezel with crisp digital time `10:09`, face name/initials, and an accent color tint mapped from `face.sampler`) instead of a plain gray SF Symbol.

---

## 2. Why `Test Notification` Fails Right After Connecting Until `Test Call` Is Tapped

### Root Cause (`ios_app/App/BandManager.swift`)
There is a **9.65-second readiness race** between `phase == .ready`, `notificationsReady`, `sendTestNotification()`, and `sendTestCall()`:

1. **`isReady` requires `notificationsReady == true` (`BandManager.swift:73`):**
   ```swift
   var isReady: Bool { phase == .ready && notificationsReady }
   ```
   - `handleCapability` (`line 643`) schedules `requestNotificationCapability(attempt: 0)` at **`t = 0.65s`**.
   - `requestNotificationCapability` (`lines 863–872`) retries every **3 seconds** up to `attempt >= 3` (**`t = 9.65s`** total!) before falling back to `markNotificationsReady("no capability reply, trying anyway")`.
2. **`setupFinished()` (`lines 691–705`) finishes around `t ~ 0.5s`:**
   - Sets `phase = .ready` (so the UI shows **Connected / Ready**) and calls `flushOutbox()` at `line 704`, **BEFORE `notificationsReady` is `true`** — so `flushOutbox()` (`guard isReady`) silently does nothing!
3. **`sendTestCall()` vs `sendTestNotification()`:**
   - `sendTestCall()` (`line 321`) only checks `guard sapReady`, so **Test Call works immediately** after connecting!
   - `sendTestNotification()` -> `enqueue(...)` (`line 224`) checks `if isReady { flushOutbox() } else { outbox.append(...) }` — so during the 0.5s–9.65s window (or if the band doesn't reply to `iconCapabilityRequest`), `Test Notification` is silently queued in `outbox` with no feedback until `markNotificationsReady` fires 9+ seconds later (often right around when the user taps `Test Call`).

### Recommended Fix (`ui-dev`)
1. In `BandManager.setupFinished()` (`line 691`) and `assumeReady()`:
   - Send `NotificationCodec.iconCapabilityRequest` immediately if `!notificationsReady` (don't wait 0.65s + 3×3s), AND reduce the fallback timeout in `requestNotificationCapability` to **1.5–2.0s** (max 1 retry), OR set `notificationsReady = true` when `setupFinished()` completes (still sending `iconCapabilityRequest` in the background).
2. In `sendTestNotification()` (`line 211`):
   - If `!isReady` when queued, call `setTransientResult("Queued notification — waiting for band…")` so it never fails silently.
3. Also check `BandManager.sendTestNotification()` button/UI: ensure `flushOutbox()` is always called when `notificationsReady` flips `true`.
