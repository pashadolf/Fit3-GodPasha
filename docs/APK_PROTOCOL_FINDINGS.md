# Galaxy Fit3 (SM-R390) Protocol & APK Findings

Evidence-backed protocol specification combining open-source reference repositories (`reference_repos/`) and static analysis of the official Samsung APKs (`Galaxy-Fit3-Plugin_2.2.14.26092941N_apkcube.apk` and `Galaxy-Wearable_2.2.72.26092361_apkcube.apk`).

---

## 1. BLE GATT & SAP Transport (Known Baseline)

Sources: `reference_repos/Fit3Bridge/docs/PROTOCOL.md`, `reference_repos/Fit3Bridge/Fit3Kit/Sources/Fit3Kit/SapCodec.swift`, `reference_repos/galaxy-fit3-companion/` (`HeartRateService.swift`, `BluetoothManager.swift`).

| Service / Characteristic | UUID | Notes |
|---|---|---|
| Samsung Data Channel (SAP) | `00001a1a-0000-1000-8000-00805f9b34fb` (`0x1A1A`) | Primary SAP transport |
| SAP Notify (Band → Phone) | `797ae4e9-2e58-4fe8-b48d-b5c79599fb9b` | + CCCD `0x2902` |
| SAP Write (Phone → Band) | `63e30bad-4206-4596-839f-e47cbf7a4b5d` | Write w/ response if `.write`, else without response |
| Standard Heart Rate | `0x180D` (char `0x2A37`) | Standard BLE HR profile (when exposed) |
| Samsung Find Device | `0000fd69-0000-1000-8000-00805f9b34fb` (`0xFD69`) | Advertised/GATT service noted in `galaxy-fit3-companion` |

- **SAP Handshake:** Band sends 105-byte capability request (`data[0] == 104`, `data[1] == 0x14`, transport MTU = `(data[0x2c] << 8) | data[0x2d]`). Phone replies raw (unframed) with the same 105 bytes with `data[1] = 0x15`.
- **SAP Framing (`SapCodec.swift`):** `prefix | body | crc16(body)` (CRC-16/ARC, big-endian). `prefix` is `[len, len]` if `transportMtu < 256`, else `[lenHi, lenLo, crc16(len) BE]`. First/single `body` starts with `[flags, seq, serviceId, serviceId, ...]`.
- **SAMessage Header (`SAMessage.swift`):** `(format << 7) | (type << 6) | messageId` (`format`: 0=fixed, 1=variable; `type`: 0=request, 1=response).

### Already-Implemented SAP Features (`Fit3Bridge/Fit3Kit/`)
- **Service 1 (OOBE / Time):** `WatchInfo` (`01 04 02 00 00 00 05 00 0e`), `DeviceStatus` (`02 01 00`), `InitSettings` / Time Sync (`0x83 ...`), `UserAgreement` (`84 01 01`).
- **Service 3 (Calls):** `08 01` enable, `0x82` contact packet (`SACallHandlerService`), `03 00/01/02` call state, `0x86` missed call, `07` delete missed call, `00` silence.
- **Service 6 (Watch Faces):** `00` all faces info, OTA transfer via Service 30.
- **Service 7 (Notifications):** `0x0d` icon capability, `0x80` popup / `0x85` silent notification, `01` delete, `08` clear all.
- **Service 11 (Battery):** `02` request → `0x42` response (`param 5` = level `0..100`, `param 6` = charging `0..3`).

---

## 2. Complete SAP Service Registry (from Fit3 Plugin APK)

Extracted from `res/2U.xml` (`hmaccessoryservices_new`) in `Galaxy-Fit3-Plugin_2.2.14.26092941N_apkcube.apk`:

| Service ID | Name | `serviceImpl` Class | Purpose |
|---:|---|---|---|
| `1` | `OOBESapServiceAgent` | `SetupWizardSapService` | OOBE, time/locale sync |
| `2` | `FMDService` | `FindMyDeviceSAPService` | **Find My Band / Find My Phone** |
| `3` | `SACall` | `SACallHandlerService` | Incoming/missed calls |
| `4` | `lbs-server` | `SALbsServerProviderImpl` | Location |
| `5` | `Weather` | `SAWeatherAgent` | **Weather push** |
| `6` | `WatchfaceSerevice` | `BandFaceSAPAgent` | Watch faces |
| `7` | `NotificationService` | `NotiSAPService` | Notifications |
| `8` | `SACalendar` | `SACalendarProviderImpl` | Calendar |
| `9` | `music_provider` | `SAMusicProviderImpl` | Media control |
| `10` | `HealthService` | `HealthSAgent` | **Health & Workouts sync** |
| `11` | `FullSettingService` | `FullSettingSAPService` | **Band Settings & Battery** |
| `15` | `WidgetsService` | `WidgetsSAPService` | Tiles/widgets order |
| `18` | `QuickMessageService` | `QuickMessagesSAPService` | Quick replies |
| `19` | `QSService` | `QSSAPService` | Quick panel order |
| `24` | `AppsSAPAgent` | `AppsSAPAgent` | App list/order |
| `30` | `OtaTransferAgent` | `OtaFileTransferAgent` | File/watchface/FW OTA |
| `31` | `Find` | `FindProviderImpl` | Samsung Find / SmartThings Find |

---

## 3. Find My Band (SAP Service `2` — `FMDService`)

Extracted from `classes3.dex` in `Galaxy-Fit3-Plugin_2.2.14.26092941N_apkcube.apk`:
- `Lcom/samsung/wearable/hostmanager/fmd/FindMyDeviceSAPService;`
- `Lcom/samsung/wearable/hostmanager/fmb/message/FMBConstants$FMBMsgId;`
- `Lcom/samsung/wearable/hostmanager/fmb/message/FMBConstants$FMBMsgParamName;`
- `Lcom/samsung/wearable/hostmanager/fmb/message/FMBConstants$FMBMsgParamValue;`
- `Lcom/samsung/wearable/hostmanager/fmb/message/FMBMessageBuilder;`
- `Lcom/samsung/wearable/hostmanager/fmb/message/FMBMessageParser;`

All packets use `SAMessageData` fixed format (`format = 0`):

| Message | Direction | Header | Payload (`SAMessageData` params) |
|---|---|---|---|
| `FIND_MY_BAND_START_ALERT_REQ` (`id = 3`) | Phone → Band | `0x03` | `[0x01, 0xB4, 0x02, callState]` (`0x01`=`ALERT_TIME`, `0xB4`=180s; `0x02`=`CALL_STATE`, `0x00` idle) |
| `FIND_MY_BAND_START_ALERT_RES` (`id = 3`) | Band → Phone | `0x43` | `param 0x00` = `RESULT` (u8), `param 0x03` = `REASON` (u8) |
| `FIND_MY_BAND_STOP_ALERT_REQ` (`id = 4`) | Phone → Band / Band → Phone | `0x04` | `[0x03, 0x01]` (`0x03`=`REASON`, `0x01`=`REASON_OK`) |

---

## 4. Weather Push (SAP Service `5` — `SAWeatherAgent`)

Extracted from `classes.dex` (`Lcom/samsung/accessory/saweather/protocol/SAWeatherMessageConstants;` & `SAWeatherMessageData;`) and cross-checked with `reference_repos/Fit3-App/.../Fit3WeatherCodec.kt`:

- **Band → Phone Requests:**
  - `0x00` (`WEATHER_ADD_CURRENT_LOCATION`)
  - `0x01` (`WEATHER_INFO`, `param 0 = 1` refresh)
- **Phone → Band Response (`WEATHER_INFO`, `id = 1`, variable):**
  - Header: `0xC1` (`format=1, type=1, id=1`), followed by **2-byte big-endian parameter count** (total packet size `<= 980` bytes).
  - **Endianness quirk:** 16-bit temperatures/values (`20..25`, `33`, `42..54`) are **little-endian `int16`**; 32-bit timestamps (`19`, `26`, `27`, `31`, `38`) are **big-endian `uint32` Unix seconds**.
  - Key param IDs (`SAWeatherMessageConstants`):
    - Settings: `6` `TEMP_SCALE` (`0`=°C, `1`=°F), `7` `AUTO_REFRESH_DURATION`, `8` `CP_TYPE` (`0`=TWC), `9` `SHOW_USE_LOCATION_POPUP`, `10` `LOCATION_ON`
    - Location (`11` total, `12` index, `18` isCurrentLocation): `13` `CITY_NAME`, `14` `CITY_STATE`, `15` `CITY_COUNTRY`, `16` `ICON_NUM_CONVERTED`, `17` `IS_DAY`, `19` `UPDATE_DATE`, `20` `TEMP`, `21` `HIGH_TEMP`, `22` `LOW_TEMP`, `23` `FEEL_LIKE_TEMP`, `24..25` yesterday high/low, `26` `SUNRISE_TIME`, `27` `SUNSET_TIME`, `28` `TIME_ZONE`
    - Hourly (`29` count ≤24, `30` index): `31` `TIME`, `32` `ICON`, `33` `TEMP`, `34` `IS_DAY`, `35` `PREC_PROP`
    - Daily (`36` count ≤6, `37` index): `38` `TIME`, `39` `ICON`, `40` `DAY_ICON`, `41` `NIGHT_ICON`, `42` `HIGH_TEMP`, `43` `LOW_TEMP`
    - Indices: `44..49` PM10/PM2.5/AQI, `50` `UV_VALUE`, `51` `UV_INDEX` (text), `52` `WIND_VALUE`, `53` `WIND_INDEX` (text), `54` `HUM_VALUE`
- **Error Response:** `buildErrorMSG()` sends `id = 3` (`0x43`, param `0x02` = error code).

---

## 5. Health & Workouts Sync (SAP Service `10` — `HealthService`)

Sources: `classes3.dex` (`Constants$ModenConstant`, `ModenParameterConstants`, `ConsolidatedSyncDataParser`, `ModenByteToJsonDataParser`) + `reference_repos/ha-galaxy-fit3/custom_components/galaxy_fit3/sap/healthsync.py` + `reference_repos/Fit3-App/.../Fit3HealthCodec.kt`, `Fit3VitalCodec.kt`, `Fit3Sleep.kt`.

### Protocol Basics & Framing
- **Epoch:** 32-bit unsigned little-endian seconds since `1990-01-01 00:00:00 UTC` (`Unix = protoTime + 631_152_000`).
- **Large Data Chunking:** Messages exceeding single-frame limits arrive as `0x3F <flags> <chunkIndex u32 LE> <payload>` (`flags & 3`: `0`=first, `1`=middle, `2`=last). Phone acknowledges with `0x3E 0x09 <chunkCount u32 LE>`.
- **Outer Moden Commands:**
  - `1` (`CHECK_STATUS`: `0x01` / `0x41`)
  - `2` (`SYNC_DATA`: `0x82` request / `0x42` ack; carries `[seq e0 <u16>] [msgInfo 04 ...] [deviceInfo 05 ...] [data blocks...]`)
  - `3` (`REQUEST_DATA`: `0x03` / `0x43`, no param-count byte)
  - `4` (`WEARABLE_MSG`: `0x04` / `0x44`, on-demand measure / exercise status)
  - `32` (`0xA0` watch capability req → `0xE0` phone capability resp with `shealth` version `>= 6_040_000`)
  - `34` (`0xA2` GM capability req → `0xE2` resp with `d0 02 d2 <versionCode u32 LE>`)
  - `52` (`0x34` plugin health capability request)

### Sync Data Types (`ModenParameterConstants$FeatureDataType`)

| Data Type | ID | Framing in `SYNC_DATA` (`0x82`) | Key Fields (Tag → Type / Meaning) |
|---|---:|---|---|
| **Steps** (`PEDO_STEP_COUNT`) | `7` | Fixed **12 fields** per record (`[hasNext u8][fields...]`) | `1` start (u32), `2` end (u32), `3` tzOffset (i32), `5` update (u32), `16` count (u32), `17` distance m (f32), `18` speed (f32), `19` kcal (f32), `20` runSteps (u32), `21` walkSteps (u32), `22` duration ms (u32), `23` version (u8) |
| **Heart Rate** (`HEART_RATE`) | `10` | **Length-prefixed** (`[hasNext u8][len u32 LE][fields...]`) | `1,2,5` start/end/update (u32), `3` tzOffset (i32), `32` bpm (u8), `33` min (u8), `34` max (u8), `36` minute bins (`u32 len` + bytes), `37` tag (u16; `21316` = resting HR) |
| **Sleep** (`SLEEP`) | `16` | **Length-prefixed** | `1,2,5` start/end/update (u32), `83` score (u8), `117` `DATA_UUID` (16B) |
| **Sleep Stage** (`SLEEP_STAGE`) | `17` | Fixed **8 fields** per record | `1,2,3,5,151,153` (4B each), `82` stage (`40001`=Awake, `40002`=Light, `40003`=Deep, `40004`=REM), `85` sleep UUID (16B) |
| **Stress** (`STRESS`) | `19` | **Length-prefixed** | `1,2,5` time (u32), `96` value (u8), `102` min (u8), `103` max (u8), `97` (4B), `98` blob |
| **SpO2** (`OXYGEN_SATURATION`) | `112` | **Length-prefixed** (`OxygenSaturationConstants`) | `1,2,5` time (u32), `117` `DATA_UUID` (16B), `169` `SPO2` (u8), `170` `HEART_RATE` (u8), `171` `MIN` (u8), `172` `MAX` (u8), `173` `TAG_ID` (u16), `174` `LOW_DURATION` (u32), `175` `BINNING_DATA` (`u32 len` + bytes) |
| **Workouts (New)** (`EXCERSISE`) | `128` | **Length-prefixed** (`parseExerciseNewByte` / `ExerciseNewConstants`) | `1,2,5` start/end/update (u32), `3` tzOffset (i32), `117` `DATA_UUID` (16B), `17` `CALORIE` (f32), `18` `DURATION` (u32), `19` `DISTANCE` (f32), `20` `EXERCISE_TYPE` (u32), `21` `EXERCISE_CUSTOM_TYPE` (`u32 len` + UTF-8), `22` `COUNT` (u32), `23` `COUNT_TYPE` (u32), `26` `MAX_SPEED` (f32), `27` `MEAN_SPEED` (f32), `34` `MAX_CADENCE` (f32), `35` `MEAN_CADENCE` (f32), `36` `MAX_HEART_RATE` (f32), `37` `MIN_HEART_RATE` (f32), `38` `MEAN_HEART_RATE` (f32), `45` `LOCATION_DATA` (`u32 len` + bytes), `46` `LIVE_DATA` (`u32 len` + bytes), `48` `ADDITIONAL` (`u32 len` + bytes), `52` `SOURCE_TYPE` (u32), `65` `TOTAL_CALORIE` (f32) |
| **Workouts (Auto / Manual)** | `12` / `27` | **Length-prefixed** (`parseExerciseByte` / `parseExerciseManualByte`) | `48` `CALORIE` (f32), `49` `DURATION` (u64), `50` `DISTANCE` (f32), `51` `EXERCISE_TYPE` (u32), `52..53` max/mean speed (f32), `54..55` max/mean cadence (f32), `56..58` max/min/mean HR, `59` `LIVE_DATA` (`u32 len`), `73` `LOCATION_DATA` (`u32 len`) |
| **Activity Day Summary** | `126` | **Length-prefixed** | `45` activeTime, `49` steps, `50` kcal, `51` distance, `78` floors |
| **Pedometer Day Summary** | `147` | **Length-prefixed** | `18` steps, `19` walkSteps, `20` runSteps, `22` kcal, `23` distance, `25` activeTime |

---

## 6. Band Settings (SAP Service `11` — `FullSettingService`)

Extracted from `classes3.dex` (`Lcom/samsung/wearable/hostmanager/setting/FullSettingConstants;`) and verified against `Fit3SettingsCodec.kt`:

| Message ID | Constant | Parameters (`PARAM_*`) |
|---:|---|---|
| `0` | `MSG_RTC_INFO_SET` | `0` locale, `1` epoch, `2` timezone, `3` roaming |
| `1` | `MSG_LANGUAGE_SET` | `4` `PARAM_LANGUAGE_INFO` (u16 LE; e.g. `13`=en, `100`=en-US) |
| `2` | `MSG_BATTERY_INFO` | `5` level (u8), `6` charging (u8) |
| `3` | `MSG_VIBRATION_INFO` | `2` `PARAM_VIBRATION_INTENSITY` (bool/u8), `1` long, `3` touch, `4` charging, `5` call, `6` notification |
| `5` | `MSG_DISPLAY_BRIGHTNESS_INFO` | `7` `PARAM_SET_BRIGHTNESS_VALUE` (u8, `1..10`) |
| `6` | `MSG_DISPLAY_INFO` | `8` `AUTO_BRIGHTNESS`, `9` `ALWAYS_ON_DISPLAY`, `10` `RAISE_WRIST_WAKE`, `11` `TOUCH_WAKE_UP`, `12` `MEDIA_CONTROL` (bools) |
| `7` | `MSG_DISPLAY_LIST_INFO` | `14` `SET_SCREEN_TIMEOUT` (`4, 7, 10, 15, 30` s; send u16 LE, reply u8), `15` `SET_SHOW_LAST_APP` |
| `8` | `MSG_ADVANCED_LIST_INFO` | `16` `DISCONNECTION_ALERT`, `17` `DOUBLE_PRESS`, `18` `STATUS_INDICATOR` (send u16 LE, reply u8) |
| `10` | `MSG_GENERAL_INFO` | `20` `WRIST_INFO` (bool: right wrist), `21` `BUTTON_POSITION_INFO` (bool: button on right) |
| `11` | `MSG_SLEEP_MODE_TURN_ON_NOW_INFO` | `22` `SLEEP_MODE_ON_OFF_INFO` (sent with `type=1` response header `0x4B`) |
| `12` | `MSG_SLEEP_MODE_SCHEDULE_INFO` | `23` enable, `24` days, `25` start time, `26` end time |
| `13` | `MSG_THEATRE_MODE_TURN_ON_NOW_INFO` | `27` `THEATRE_MODE_ON_OFF_INFO` (sent with `type=1` response header `0x4D`) |
| `32` | `MSG_FULL_SETTING_INFO` | `0x20` request → `0x60` response (`paramCount` + params `0..21`; `5,6,14,15,16,17,18` are u16 LE, others u8) |
| `33` | `MSG_RESET_BAND` | Factory reset |
| `34` | `MSG_BAND_WEAR_STATUS_INFO` | `33` `BAND_WEAR_STATUS` |
| `35` | `MSG_WRIST_DETECTION_INFO` | Wrist detection |
| `36` | `MSG_DND_SYNC_WITH_PHONE_ON_OFF` | `36` `DND_SYNC_WITH_PHONE` |
| `38` | `MSG_PRESS_HOLD_KEY_LAUNCH_APP_ON_OFF` | `38` `PRESS_HOLD_KEY` |
| `39` | `MSG_STATUS_INDICATOR_ON_OFF` | `39` `STATUS_INDICATION` |
| `43` | `MSG_RESTART_BAND` | Reboot band |
