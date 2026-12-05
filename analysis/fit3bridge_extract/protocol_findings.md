# Fit3Bridge Protocol & Binary Findings

Extracted from `Payload/Fit3Bridge.app/Fit3Bridge` (arm64 Mach-O, 4,639,264 bytes) via Mach-O section parsing (`__TEXT.__cstring`, `__TEXT.__swift5_reflstr`, `__TEXT.__objc_classname`, `__TEXT.__objc_methname`, and `__TEXT.__text` cross-references).

---

## 1. Discovered Classes & Protocols (`__objc_classname`)

Key Swift/ObjC classes in `Fit3Bridge`:
- `BLEManager` (`CBCentralManagerDelegate`, `CBPeripheralDelegate`)
- `SAPFragmentAssembler`, `LargeDataAssembler`
- `PhoneGPS` (`CLLocationManagerDelegate`), `GPSPauseStore`, `GPSRouteStore`, `GPSCheckpoint`, `LbsSample`
- `RemoteCamera` (`RemoteCameraNotificationDelegate`, `UNUserNotificationCenterDelegate`), `CameraEngine` (`AVCapturePhotoCaptureDelegate`)
- `CalendarService`
- `NowPlayingMonitor`, `MediaController`
- `HealthStore`, `HealthMetricsStore`, `LiveHeart`, `MedicalInfoStore`
- `BandFaceStore`, `BandSettingsStore`, `CallBridge`, `PhoneBattery`, `PhoneWorkout`, `WeatherService`, `WorkoutSession`, `WorkoutLive`

---

## 2. `BLEManager` — BLE / SAP Transport & Core Commands

### BLE Characteristics & Properties (`swift5_reflstr` / `cstring`)
- BLE GATT fields: `hrService`, `hrMeasurement` (`2A37` — re-subscribes if no HR reading for > 2 min), `sapService`, `sapNotifyPrefix`, `sapWritePrefix`.
- Central Manager restore ID: `com.fit3bridge.central`.
- SAP assemblers: `SAPFragmentAssembler`, `LargeDataAssembler`.
- Battery/DND/Profile/WatchFace/Settings UserDefaults keys: `bandPeripheralID`, `bandIconsSent`, `bandReset`, `bandReset.v1`, `bandSetup`, `bandDNDPending`, `bandLanguageOverride`, `bandBlockedApps.v1`, `bandModesConfirmed.v2`, `bandModesTheaterEnd`, `bandModesSleepBySchedule`, `bandModesScheduleNight`, `bandPendingWrites`, `bandHealthWritten`, `bandShowWhileUsingPending`, `bandShowWhileUsingPhone`, `bandShowWhileUsingPhone.choice`, `bandMedicalInfo.v1`.

### SAP Service IDs & Observed Command Payloads
| SAP Service ID | Hex | Feature | Observed Commands / Messages |
| :--- | :--- | :--- | :--- |
| `01` | `0x01` | OOBE / Setup | `USER_AGREEMENT 84 01 01` (initial setup acceptance) |
| `04` | `0x04` | Location / `PhoneGPS` | `0x82`..`0x86` requests; `C3` / `C4 02` responses (details below) |
| `06` | `0x06` | WatchFaces | List (`06`), change/order, delete (`43`/`44`/`45`/`03` responses) |
| `07` | `0x07` | Notifications | App icon chunks (`APP_ICON_`, `3E`), block (`01`)/no-block (`00`) responses, capabilities (`0x03`, `0x83`, `0x4D`) |
| `08` | `0x08` | Calendar | Today's events sync & change notifications (`CalendarService`) |
| `09` | `0x09` | Media / `NowPlaying` | Media widget state & button events (`play`, `pause`, `togglePlayPause`, `nextTrack`, `previousTrack`, volume) |
| `0A` | `0x0A` | Health | `REQUEST_DATA`, `SYNC_DATA`, `0xA0` capabilities, sleep stages, workouts, stress histogram, health preferences, raw tags |
| `0B` | `0x0B` | Settings / Control | `0B 21` factory reset request, `0B 61` reset ack, `0B 2B` reboot, `8E 01` mode config, `12 00 01` / `12 00 00` phone battery request |
| `17` | `0x17` (23) | `RemoteCamera` | Band -> Phone camera control ack & shutter trigger (details below) |
| `1D` | `0x1D` (29) | `MedicalInfoStore` | Phone -> Band medical info push (`1D`, must fit in a single GATT write; empty clears band) |
| `1F` | `0x1F` (31) | `FindPhoneAlert` | `cmd 0D` (vibrate ON), `cmd 0F` (vibrate OFF), band confirmation |

---

## 3. `PhoneGPS` — Workout GPS Sharing (SAP Service `04`)

### Incoming Band Commands (Channel `04`)
Observed command/opcode comparisons in `PhoneGPS` channel `04` handler (`0x10018fc00..0x100190100`):
- `0x82`, `0x83`, `0x84`, `0x85`: GPS session / sample / control requests from band.
- `0x86`: Band queries whether phone GPS is enabled (`"la banda pregunta si el GPS está encendido"`).
- Location setting change request from band: rejected with `C4 02` (`"la banda pide cambiar el ajuste de ubicación → no se puede (C4 2)"`).
- Unhandled/legacy opcodes logged via `"canal 04: %02X (%d B)"`.

### Outgoing Phone -> Band Payloads & Control Flags
- `C3` GPS sample/status packet:
  - Status `3/7`: GPS off / exercise does not use GPS (`"→ c3 3/7 (GPS apagado)"`).
  - Field `3F`: Auto-pause flag (`3F = 01` when phone auto-pauses after `> N s` below speed threshold; repeats previous sample and suppresses further samples until movement resumes; `3F = 00` when movement resumes or normal).
  - Fields `3D` and `3E`: Duration / moving time in seconds (`"3D %.0f s, 3E %.0f s"`).
- Additional workout/GPS subcommands in `PhoneGPS` / `WorkoutSession`:
  - `08`: Auto-pause on/off (`"08 autopausa on/off"`)
  - `09`: Auto-pause settings (`"09 ajustes de autopausa"`, threshold `apUmbral`, `apVentanaPausa`, `apVentanaSigue`)
  - `0A`: Repeat GPS status (`"0A repetir estado del GPS"`)
  - `1D`: Phone auto-pause state (`"1D ="`)
  - `20`: Pending end (`"20 fin pendiente"`)

### `LbsSample` & Persistence Keys (`swift5_reflstr` / `cstring`)
Local GPS sample model keys:
- `time`, `latitude`, `longitude`, `distance`, `flatTimeMs`, `altitude`, `maxAltitude`, `minAltitude`, `speed`, `maxSpeed`, `avgSpeed`, `pace`, `maxPace`, `avgPace`, `kcal`, `steps`, `gpsStatus`, `accuracy`, `durationMs`, `movingMs`, `autoPaused`
- Checkpoint/route fields: `t`, `lat`, `lon`, `alt`, `h`, `v`, `speed`, `course`, `auto`, `estado`, `delCorte`, `rutaDesde`, `autoPausa`
- Persistence files: `gps-sesion.json`, `gps-pausas.json`, `gps-routes`, `workout-en-curso.json`, `workout-en-curso-respaldo.json`
- UserDefaults key: `phoneGPS.enabled`, `workout.autoPause`

---

## 4. `RemoteCamera` — Remote Shutter Control (SAP Service `0x17` / 23)

- **SAP Service ID**: `0x17` (23) (`0x1001c2618`, `0x1001c2748`, `0x1001c2900`).
- **Band -> Phone frames on `0x17`**:
  - **Camera UI Accepted** (`"📷 la banda aceptó mostrar el control de cámara"`): 5-byte frame matching `byte[2] == 0x40`, `byte[3] == 0x07` (with `0x07` / `0x01` checks at `0x1001c2800..0x1001c2830`).
  - **Shutter / Take Photo Request** (`"📷 la banda pide foto"`): 5- or 6-byte frame matching `byte[2] == 0x44` or `0x45`, subcommand `0x01` or `0x02` (`0x1001c2878..0x1001c28e8`).
- **iOS Integration**:
  - Uses `AVCapturePhotoCaptureDelegate` (`CameraEngine`) with `session`, `output`, `input`, `position`, `flash`, `shutter`, `onSaved`.
  - Notification category/action: `com.fit3bridge.camera`, action `openCamera` (`UNUserNotificationCenterDelegate`).

---

## 5. `CalendarService` — Event Sync (SAP Service `08`)

- Uses EventKit (`EKEventStore`, `requestFullAccessToEventsWithCompletion:`, `eventsMatchingPredicate:`, `predicateForEventsWithStartDate:endDate:calendars:`, `calendarItemIdentifier`).
- **State properties**: `store`, `authorized`, `lastSent`, `lastListDay`, `onChange`.
- **Protocol behavior** (`0x100028ca0..0x100029040`, `0x100033dd8`):
  - Band requests today's events (`"📅 la banda pide los eventos de hoy"`).
  - Band requests a specific/unknown event (`"📅 la banda pidió un evento desconocido"`).
  - Phone sends calendar payload to band (`"📅 calendario → banda: ... mensaje(s)"`) and notifies band on `EKEventStoreChanged` (`"📅 el calendario cambió → aviso a la banda"`).

---

## 6. `NowPlaying` — Media Info & Controls (SAP Service `09`)

- **Class**: `NowPlayingMonitor`, `MediaController`.
- **Monitored fields** (`swift5_reflstr`):
  - `title`, `artist`, `durationMs`, `positionMs`, `playing`, `appId`, `source`
- **Controls** (`MediaController` / `MPMusicPlayerController.systemMusicPlayer`):
  - `play`, `pause`, `togglePlayPause`, `nextTrack`, `previousTrack`, `hiddenVolumeView` (for system volume), `nowPlayingItem`.
  - Default/supported app ID: `com.apple.Music` (Apple Music public API).
- **Band <-> Phone events** (`0x10003df74`, `0x10003e3d8`, `0x10003ecd4`):
  - Band media widget requests state (`"widget multimedia pide"`), reports widget state (`"widget multimedia: estado"`), sends media button presses (`"botón multimedia:"`), and adjusts volume (`"volumen banda:"`).
  - Phone pushes track metadata (`"▶︎ Now Playing → banda:"`).
  - Notification/identifier: `com.fit3bridge.nowplaying`, `nowplaying`.

---

## 7. `FindPhoneAlert` — Find Band & Find Phone (SAP Service `0x1F` / 31)

- **Phone -> Band (Find Band)**:
  - `cmd 0D` (`0x0D`): Start band vibration (`"TX FIND vibración ON (cmd 0D)"` at `0x10002e914`).
  - `cmd 0F` (`0x0F`): Stop band vibration (`"TX FIND vibración OFF (cmd 0F)"` at `0x10002ebc0`).
- **Band <-> Phone (Find Phone)**:
  - Band triggers phone alert; phone plays `find-phone.wav` (embedded in app bundle) and posts local notification (`"Tu Fit3 está buscando tu iPhone"` / `"¡Aquí estoy! Toca para dejar de sonar."`).
  - Phone -> Band acknowledgment: `"📱 → banda: teléfono encontrado"`.
  - Band -> Phone confirmation: `"📱 la banda confirmó «teléfono encontrado»"` (`0x10004052c`).

---

## 8. `HealthStore` & `MedicalInfoStore` — Health Sync & Medical Info

- **BLE Live Heart Rate**:
  - Standard GATT Heart Rate Measurement characteristic `2A37` (re-subscribes if no readings for > 2 minutes).
- **SAP Health Channel (`0x0A`)** (`0x100047a00..0x100048c50`):
  - `0xA0`: Band requests health capabilities (`"salud: la banda pide capacidades → respondo como Galaxy Wearable"`).
  - `REQUEST_DATA` (with `seq`), `SYNC_DATA` (with `seq` & chunking/reordering).
  - Decoded data types: `steps` (`hourlySteps(from:)`), `distance`, `sportDistances`, `energy` / `basal` (`healthBasal.lastHour.v1`), `heart` (`hrMin`, `hrMax`, `hrMean`, `hrLive`), `sleepType` & `stages` (`remSeconds`, `stage`), `floorsType`, `spo2Type` (`minSpo2`, `maxSpo2`), `stress` (`stress-histogram.bin`), `waterType` (`ml`), `workouts`, and band health preferences.
  - Day calories field: `kcal (campo 16)` / `kcal (7C)`.
  - Raw unparsed tags logged to `%@-tag%02X-seq%04X.bin` (`health-raw`).
  - Persisted metrics file: `health-metrics.json`; UserDefaults: `healthProfile.lastGood.v1`, `healthBasal.lastHour.v1`.
  - HealthKit workout metadata keys: `Fit3BridgeMaximumHeartRate`, `Fit3BridgeAverageHeartRate`.
- **Medical Info (`MedicalInfoStore`, SAP Service `0x1D` / 29)**:
  - Fields: `name`, `conditions`, `allergies`, `medications`, `bloodType`, `notes`, `address`, `donor`.
  - Sent on SAP service `0x1D` (`"🩺 datos médicos → banda (1D, "`); must fit in a single GATT write; empty payload clears medical info on the band.
  - UserDefaults key: `bandMedicalInfo.v1`.
