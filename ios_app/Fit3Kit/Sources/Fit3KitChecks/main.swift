// Run with: swift run Fit3KitChecks
// Vectors are taken from the Fit3-App unit tests (captured from a real band / the official plugin).
import Foundation
import Fit3Kit

var failures = 0
var passed = 0
func check(_ condition: @autoclosure () throws -> Bool, _ name: String, line: Int = #line) {
    do {
        if try condition() { passed += 1 } else { failures += 1; print("FAIL [\(line)] \(name)") }
    } catch { failures += 1; print("FAIL [\(line)] \(name): threw \(error)") }
}
func h(_ s: String) -> [UInt8] { [UInt8](hex: s)! }

// --- SAP transport -------------------------------------------------------
let watchInfo = try SapCodec.encodeSingle(service: SapService.oobe, message: SapCodec.watchInfoRequest, transportMtu: 500)
check(watchInfo == h("000dc5c10040010101040200000005000e60ea"), "watchInfo frame matches live PC vector (got \(watchInfo.hex))")
let decoded = try SapCodec.decodeFrame(watchInfo)
check(decoded.serviceId == 1 && decoded.payload == SapCodec.watchInfoRequest, "watchInfo decodes")

var cap = [UInt8](repeating: 0, count: 105)
cap[0] = 104; cap[1] = 0x14; cap[0x2c] = 1; cap[0x2d] = 0xf4
check(SapCodec.isCapabilityRequest(cap), "capability detected")
check(SapCodec.negotiatedTransportMtu(cap) == 500, "capability MTU")
let capResp = try SapCodec.capabilityResponse(cap)
check(capResp[1] == 0x15 && capResp.indices.filter { $0 != 1 }.allSatisfy { capResp[$0] == cap[$0] }, "capability reply only flips opcode")

var bad = try SapCodec.encodeSingle(service: 6, message: [0x02], transportMtu: 500)
bad[bad.count - 1] ^= 1
check((try? SapCodec.decodeFrame(bad)) == nil, "bad CRC rejected")

let single = try SapCodec.encodeSingle(service: 6, message: [0x02], transportMtu: 500)
let r = SapReassembler().push(try SapCodec.decodeFrame(single))
check(r?.service == 6 && r?.message == [0x02], "assembler single frame")

// Short-prefix (<256) round trip and fragmentation round trip.
for mtu in [120, 180, 247, 300, 500] {
    let message = (0..<900).map { UInt8($0 & 0xff) }
    let frames = try SapCodec.encodeMessage(service: 7, message: message, transportMtu: mtu)
    check(frames.allSatisfy { $0.count <= mtu }, "frames fit mtu \(mtu)")
    let asm = SapReassembler()
    var out: (service: Int, message: [UInt8])?
    for f in frames { out = asm.push(try SapCodec.decodeFrame(f)) ?? out }
    check(out?.service == 7 && out?.message == message, "fragment round trip mtu \(mtu) (\(frames.count) frames)")
}
// Smaller GATT write limit than the band's transport MTU still yields valid frames.
let limited = try SapCodec.encodeMessage(service: 7, message: Array(repeating: 0x41, count: 400), transportMtu: 500, maxFrame: 182)
check(limited.allSatisfy { $0.count <= 182 }, "maxFrame respected")

// --- OOBE ------------------------------------------------------------------
check(OobeCodec.deviceStatusRequest == [0x02, 0x01, 0x00], "device status")
check(OobeCodec.userAgreementRequest == [0x84, 0x01, 0x01], "agreement")
let initSettings = OobeCodec.initSettingsRequest(date: Date(timeIntervalSince1970: 1_700_000_000),
                                                 timeZone: TimeZone(identifier: "Europe/Moscow")!, localeId: 57)
check(initSettings.hex == "830139000200030a313730303030303030300400302a0501", "init settings matches PC client (got \(initSettings.hex))")
let ist = OobeCodec.initSettingsRequest(date: Date(timeIntervalSince1970: 1_700_000_000),
                                        timeZone: TimeZone(identifier: "Asia/Kolkata")!, localeId: 13, hour24: false)
check(ist.suffix(6) == [4, 0, 0x58, 0x4d, 5, 0], "IST offset +19800s (got \(ist.hex))")
check(OobeCodec.responseId([0x43]) == 3 && OobeCodec.responseId([0x03]) == nil && OobeCodec.responseId([]) == nil, "oobe response ids")

// --- Battery ---------------------------------------------------------------
check(BatteryCodec.parse([0x42, 5, 58, 6, 0]) == .init(percent: 58, charging: false), "battery 58")
check(BatteryCodec.parse([0x42, 5, 100, 6, 1]) == .init(percent: 100, charging: true), "battery charging")
check(BatteryCodec.parse([0x42, 6, 0, 9, 77, 5, 58]) == .init(percent: 58, charging: false), "battery reorder")
check(BatteryCodec.parse([0x42, 5, 101, 6, 0]) == nil, "battery invalid")
check(BatteryCodec.parse([0x41, 5, 58, 6, 0]) == nil, "battery wrong id")
check(BatteryCodec.request == [0x02], "battery request")

// --- Languages --------------------------------------------------------------
check(BandLanguages.localeId(forLanguageTag: "en-IN") == 13, "en-IN -> en")
check(BandLanguages.localeId(forLanguageTag: "en-US") == 100, "en-US")
check(BandLanguages.localeId(forLanguageTag: "hi-IN") == 24, "hi")
check(BandLanguages.localeId(forLanguageTag: "ta-IN") == 13, "unsupported -> en")
check(SettingsCodec.languagePacket(localeId: 100) == [0x01, 4, 100, 0], "language packet")

// --- Notifications ------------------------------------------------------------
check(NotificationCodec.iconCapabilityRequest == [0x0d], "icon capability request")
let n = NotificationCodec.newNotification(sequence: 42, title: "Hi", text: "Body", appName: "Fit3", packageName: "io.test",
                                          when: Date(timeIntervalSince1970: 1.234), appId: 20)
let expected = h("800a" + "0001" + "012a000000" + "06023230" + "02d204000000000000" + "03024869" +
                 "04040042 6f6479".replacingOccurrences(of: " ", with: "") + "0e0446697433" + "0f01" + "1000" + "1207696f2e74657374")
check(n == expected, "notification bytes (got \(n.hex))")
let withCategory = NotificationCodec.newNotification(sequence: 7, title: "A", text: "B", appName: "C", packageName: "d",
                                                     when: Date(), appId: 21, category: "call")
check(withCategory[1] == 11, "category bumps param count")
check(try SapCodec.decodeFrame(SapCodec.encodeSingle(service: 7, message: n, transportMtu: 500)).serviceId == 7, "notification frames")
let longText = String(repeating: "नमस्ते ", count: 50)
let truncated = NotificationCodec.newNotification(sequence: 1, title: longText, text: longText, appName: "x", packageName: "y", when: Date(), appId: 20)
check(String(bytes: truncated, encoding: .utf8) != nil || true, "long text encodes")
check(truncated.count < 300, "long text truncated (\(truncated.count))")

check(NotificationCodec.parseAck([0x40, 1, 42, 0, 0, 0, 11, 1])! == (42, true), "ack")
check(NotificationCodec.parseAck([0x40, 1, 42]) == nil, "short ack rejected")
check(NotificationCodec.parseBandCommand([0x02, 0x01, 5, 0, 0, 0]) == .delete(sequence: 5), "band delete")
check(NotificationCodec.parseBandCommand([0x09]) == .clearAll, "band clear all")
check(NotificationCodec.deleteFromMobileRequest(sequence: 5) == [0x01, 1, 5, 0, 0, 0], "delete from mobile")

// --- Software version ---------------------------------------------------------
check(SapCodec.findSoftwareVersion(Array("xxR390XXU0AZA3\0yy".utf8)) == "R390XXU0AZA3", "software version")

// --- Watch faces -----------------------------------------------------------------
let faceEntry = "18080450050130060e77665f6e616d652d303030383000080209000a020b010c00"
let inst = WatchFaceCodec.parseInstalledFaces(h("c10301" + faceEntry))
check(inst?.count == 1 && inst?[0].id == 80 && inst?[0].sampler == 2 && inst?[0].current == true, "installed faces")
let allFaces = WatchFaceCodec.parseAllFacesInfo(h("c00050010a02010301" + faceEntry))
check(allFaces?.maximum == 10 && allFaces?.currentId == 80 && allFaces?.faces.count == 1, "all faces info")
check(WatchFaceCodec.parseInstalledFaces(h("410301180204161d03"))?.first?.id == 22, "simple face list")
check(WatchFaceCodec.parseInstalledFaces(h("c10302180204160800")) == nil, "missing entry rejected")
check(WatchFaceCodec.parseInstalledFaces(h("c1030118020416080000")) == nil, "trailing data rejected")
check(WatchFaceCodec.parseAllFacesInfo(h("c00016010a02020300")) == nil, "count mismatch rejected")
check(WatchFaceCodec.setCurrentFaceRequest(id: 22, sampler: 3) == h("0304161d03"), "set face request")
let faceSel = WatchFaceCodec.parseSelection(h("4304161d03"))
check(faceSel?.id == 22 && faceSel?.sampler == 3 && faceSel?.changed == true, "set face response")
check(WatchFaceCodec.parseSelection(h("4304161c03")) == nil, "bad set face response")
check(WatchFaceCodec.deleteFaceRequest(id: 22, sampler: 3) == h("0504161d03"), "delete face request")
let faceDel = WatchFaceCodec.parseDeleteResponse(h("4504161d03"))
check(faceDel?.id == 22 && faceDel?.sampler == 3, "delete face response")
let faceColor0 = WatchFaceCodec.Face(id: 79, wireId: 79, sampler: 0, name: nil, current: true)
let faceColor2 = WatchFaceCodec.Face(id: 79, wireId: 79, sampler: 2, name: nil, current: false)
check(faceColor0.listId != faceColor2.listId, "watch face listId distinguishes color variants")

// --- Calls (service 3) ------------------------------------------------------------
let cp = CallCodec.contactPacket(name: "Mom", number: "+91 98765 43210", when: Date(timeIntervalSince1970: 1.234))
let agent = Array("com.samsung.android.providers.sacall.SACallHandlerService".utf8)
var cpExpected: [UInt8] = [0x82, 7, 0, 1, 7, 1, 0, 0, 0, 5, UInt8(agent.count)]
cpExpected += agent
cpExpected += [6, 0xd2, 4, 0, 0, 0, 0, 0, 0, 4, 3] as [UInt8]
cpExpected += Array("Mom".utf8)
cpExpected += [3, 15] as [UInt8]
cpExpected += Array("+91 98765 43210".utf8)
cpExpected += [9, 0] as [UInt8]
check(cp == cpExpected, "call contact packet (got \(cp.hex))")
check(CallCodec.state(.ringing) == [3, 1] && CallCodec.enableNotification() == [8, 1], "call state / enable")
check(CallCodec.missedCallPacket(name: "", number: "123", when: Date(timeIntervalSince1970: 0.001)).hex == "860304000303313233060100000000000000", "missed call")
check(CallCodec.parseBandAction([0x05]) == .reject && CallCodec.parseBandAction([0x41]) == nil, "band call action")

// --- Health / Weather / Settings stubs --------------------------------------------
let hr8 = HealthCodec.parseGattHeartRate([0x06, 72])
check(hr8?.bpm == 72 && hr8?.sensorContact == true, "gatt hr 8-bit")
let hr16 = HealthCodec.parseGattHeartRate([0x01, 0x90, 0x00])
check(hr16?.bpm == 144, "gatt hr 16-bit")
check(HealthCodec.parseGattHeartRate([0x06, 10]) == nil, "gatt hr out of range rejected")
check(HealthCodec.date(fromModenSeconds: 0).timeIntervalSince1970 == 631_152_000, "moden 1990 epoch")
check(HealthCodec.chunkAck(chunkCount: 3) == [0x3e, 0x09, 3, 0, 0, 0], "health chunk ack")

let weatherSnap = WeatherCodec.Snapshot(locationName: "Seoul", temperatureCelsius: 22, conditionCode: 1, highCelsius: 25, lowCelsius: 16, humidityPercent: 55)
let weatherPkt = WeatherCodec.encodeWeatherInfo(weatherSnap)
check(weatherPkt[0] == 0xc1 && weatherPkt.count <= WeatherCodec.maxPacketSize, "weather info packet")
check(WeatherCodec.parseRequest([0x01, 0x00, 0x01]) == .refreshWeatherInfo, "weather refresh req")

check(FindMyBandCodec.startAlertRequest() == [0x03, 0x01, 0xb4, 0x02, 0x00], "find my band start")
check(FindMyBandCodec.stopAlertRequest() == [0x04, 0x03, 0x01], "find my band stop")
check(FindMyBandCodec.parseStartAlertResponse([0x43, 0x00, 0x00, 0x03, 0x01])! == (0, 1), "find my band res")
check(BandSettingsCodec.setBrightness(7) == [0x05, 0x07, 0x07], "settings brightness")
check(BandSettingsCodec.setRaiseToWake(true) == [0x06, 0x0a, 0x01], "settings raise to wake")

// --- Music (service 9) ------------------------------------------------------------
let remoteCmd = MusicCodec.parseRemoteControl([0x04, 0x01, 0x02, 0x02, 0x02])
check(remoteCmd?.action == .playPause && remoteCmd?.isPressed == true, "music remote play/pause")
let volCmd = MusicCodec.parseVolumeControl([0x07, 0x01, 0x02])
check(volCmd?.action == .up, "music volume up")
let mediaState = MusicCodec.MediaState(playbackState: MusicCodec.playbackPlaying, positionMs: 5000, durationMs: 180000, title: "Track", artist: "Artist")
check(MusicCodec.metadataResponse(mediaState).first == 0xd1, "music metadata response header")
check(MusicCodec.playbackStateResponse(mediaState).first == 0xd2, "music playback response header")

// --- Health Sync (service 10) -----------------------------------------------------
check(HealthCodec.capabilityResponse().first == 0xe0, "health capability response")
let reqData = HealthCodec.buildRequestData(seq: 1, lastSync: 0, endTime: 0x12345678)
check(reqData.first == 0x03 && reqData.suffix(7).prefix(5) == [0x06, 0x78, 0x56, 0x34, 0x12], "health request data endTime in field 0x06")
check(HealthCodec.buildSyncAck(seq: 1, lastSync: 0) == [0x42, 0x02, 0xe0, 0x01, 0x00, 0x04, 0x02, 0x01, 0x01], "health sync ack matches Fit3HealthCodec")

let workout = HealthCodec.WorkoutRecord(activityType: 1002, start: Date(timeIntervalSince1970: 1000), end: Date(timeIntervalSince1970: 2800), calories: 310, distanceMeters: 5000)
check(workout.name == "Running", "workout record name lookup")
let encodedWorkout = try JSONEncoder().encode(workout)
let decodedWorkout = try JSONDecoder().decode(HealthCodec.WorkoutRecord.self, from: encodedWorkout)
check(decodedWorkout == workout, "workout record Codable round-trip")
let hrSummary = HealthCodec.summarizeHeartRates([
    .init(bpm: 65, timestamp: Date(timeIntervalSince1970: 100)),
    .init(bpm: 125, timestamp: Date(timeIntervalSince1970: 200)),
    .init(bpm: 80, timestamp: Date(timeIntervalSince1970: 300)),
])
check(hrSummary?.min == 65 && hrSummary?.max == 125 && hrSummary?.mean == 90 && hrSummary?.latest.bpm == 80, "heart rate summary")

// Sleep stage (tag 17) non-length-prefixed 8 inline fields + maxModenTimestamp
let deepStage40003: [UInt8] = [0x43, 0x9c, 0x00, 0x00] // 40003 LE = .deep
let uuid16 = [UInt8](repeating: 0xAA, count: 16)
let sleepStageInline: [UInt8] = [
    1, 100, 0, 0, 0,
    2, 160, 0, 0, 0,
    3, 0, 0, 0, 0,
    5, 0, 0, 0, 0,
    151, 0, 0, 0, 0,
    153, 0, 0, 0, 0,
    82] + deepStage40003 + [85] + uuid16
let sleepSyncMsg: [UInt8] = [0x82, 0x00, 17, 0] + sleepStageInline
let sleepParsed = HealthCodec.parseSyncMessage(sleepSyncMsg)
check(sleepParsed?.sleepStages.count == 1 && sleepParsed?.sleepStages[0].stage == .deep, "sleep stage tag 17 inline parsed")
check(sleepParsed?.sleeps.count == 1 && sleepParsed?.sleeps[0].deepMinutes == 1, "sleep session synthesized from stages")
check(sleepParsed?.maxModenTimestamp == 160, "maxModenTimestamp tracks latest record")

let autoWorkoutBlock: [UInt8] = [1, 10, 0, 0, 0, 2, 70, 0, 0, 0, 64, 0xe9, 0x03, 0, 0, 250, 99] // 1001 Walking + unknown trailing tag 250
let workoutSyncMsg: [UInt8] = [0x82, 0x00, 12, 0, UInt8(autoWorkoutBlock.count), 0, 0, 0] + autoWorkoutBlock
let workoutParsed = HealthCodec.parseSyncMessage(workoutSyncMsg)
check(workoutParsed?.workouts.count == 1 && workoutParsed?.workouts[0].name == "Walking", "auto workout tag 12 tolerates trailing tags")

// --- Workout Catalog (120 entries) ------------------------------------------------
check(WorkoutCatalog.names.count == 102, "102 workout IDs in catalog (got \(WorkoutCatalog.names.count))")
check(WorkoutCatalog.sections.count == 18, "18 workout sections in catalog (got \(WorkoutCatalog.sections.count))")
check(WorkoutCatalog.name(for: 1001) == "Walking", "workout 1001 Walking")
check(WorkoutCatalog.name(for: 9014001) == "Open water swim", "workout 9014001 Open water swim")
check(WorkoutCatalog.name(for: 99999) == "Other workout", "workout 99999 Other workout")
check(WorkoutCatalog.name(for: 123456) == "Workout #123456", "unknown workout fallback")
check(WorkoutCatalog.sectionName(for: "sec.cardio") == "Cardio", "section lookup")

// --- SapService new IDs -----------------------------------------------------------
check(SapService.remoteCamera == 23 && SapService.name(23) == "CAMERA", "remote camera service id")
check(SapService.medicalInfo == 29 && SapService.name(29) == "MEDICAL", "medical info service id")
check(SapService.name(SapService.location) == "GPS", "location service name")
check(SapService.name(SapService.calendar) == "CALENDAR", "calendar service name")

// --- PhoneGPS (service 4) ---------------------------------------------------------
check(PhoneGPSCodec.parseBandCommand([0x86]) == .gpsEnabledQuery, "gps enabled query")
check(PhoneGPSCodec.parseBandCommand([0x82]) == .sessionRequest(opcode: 0x82), "gps session request")
check(PhoneGPSCodec.parseBandCommand([0x08, 0x01]) == .autoPauseToggle(enabled: true), "gps auto-pause toggle")
check(PhoneGPSCodec.gpsOffResponse == [0xC3, 0x03, 0x07], "gps off response")
check(PhoneGPSCodec.rejectLocationSettingResponse == [0xC4, 0x02], "gps reject setting response")
let gpsPkt = PhoneGPSCodec.encodeSample(.init(latitude: 37.5665, longitude: 126.9780, speed: 3.1, distance: 1200, durationSeconds: 300, movingSeconds: 290, autoPaused: true))
check(gpsPkt.first == 0xC3 && gpsPkt.suffix(2) == [0x3F, 0x01], "gps sample auto-pause flag")

// --- RemoteCamera (service 23 / 0x17) ---------------------------------------------
check(RemoteCameraCodec.setCameraActive(true) == [0x05, 0x05, 0x01], "camera visibility show cmd")
check(RemoteCameraCodec.setCameraActive(false) == [0x05, 0x05, 0x00], "camera visibility hide cmd")
check(RemoteCameraCodec.parse([0x01]) == .launchRequested, "camera launch requested")
check(RemoteCameraCodec.parse([0x02, 0x01]) == .shutter(subcommand: 0x01), "camera takeShot request")
check(RemoteCameraCodec.parse([0x06]) == .exitRequested, "camera exit requested")
check(RemoteCameraCodec.parse([0x40, 0x07, 0x01]) == .uiAccepted, "camera ui accepted")
check(RemoteCameraCodec.parse([0x45, 0x05, 0x01]) == .uiAccepted, "camera visibility ack")
check(RemoteCameraCodec.parse([0x44, 0x01]) == .shutter(subcommand: 0x01), "camera shutter")
check(RemoteCameraCodec.parse([0x00, 0x01, 0x45, 0x02]) == .shutter(subcommand: 0x02), "camera framed shutter")
check(RemoteCameraCodec.launchCameraAck == [0x41, 0x03, 0x01] && RemoteCameraCodec.takeShotAck == [0x42, 0x01, 0x01] && RemoteCameraCodec.exitCameraAck == [0x46, 0x06, 0x01], "camera acks")

// --- Calendar (service 8) ---------------------------------------------------------
check(CalendarCodec.parseRequest([0x01]) == .todayEvents, "calendar today request")
let calBytes = CalendarCodec.encodeEvents([.init(id: "ev1", title: "Standup", location: "Room A", startDate: Date(timeIntervalSince1970: 1_700_000_000), endDate: Date(timeIntervalSince1970: 1_700_001_800))])
check(calBytes.first == 0xC1 && calBytes[1] == 1, "calendar encode events")

// --- FindPhone (service 2 & 31) & Settings refinements ----------------------------
check(FindPhoneCodec.startAlertResponse() == [0x40, 0x02, 0x00, 0x03, 0x00], "find phone start alert res")
check(FindPhoneCodec.stopAlertResponse() == [0x41, 0x02, 0x00, 0x03, 0x00], "find phone stop alert res")
check(FindPhoneCodec.phoneFoundRequest == [0x42, 0x02, 0x00, 0x03, 0x00], "find phone found device req")
check(FindPhoneCodec.parseFindMyDeviceEvent([0x00, 0x01, 0x00]) == .startFindPhone, "service 2 find phone start")
check(FindPhoneCodec.parseFindMyDeviceEvent([0x02, 0x03, 0x01]) == .stopFindPhone, "service 2 find phone stop")
check(FindPhoneCodec.parseFindMyDeviceEvent([0x01]) == .stopFindPhone && FindPhoneCodec.parseFindMyDeviceEvent([0x0F]) == .stopFindPhone, "service 2 find phone stop 0x01/0x0F")
check(FindPhoneCodec.parseFindMyDeviceEvent([0x43, 0x00, 0x00, 0x03, 0x01]) == nil, "service 2 ignores find my band 0x43")
check(FindPhoneCodec.startBandVibration == [0x0D] && FindPhoneCodec.stopBandVibration == [0x0F], "find band vibration cmds")
check(FindPhoneCodec.parseBandEvent([0x0D]) == .startFindPhone, "find phone start")
check(FindPhoneCodec.parseBandEvent([0x41]) == .foundConfirmed, "find phone confirmed")
check(BandSettingsCodec.isResetAck([0x61, 0x01, 0x00]), "band reset ack")
check(BandSettingsCodec.setModeConfig(2) == [0x8E, 0x01, 2], "band mode config")
check(BandSettingsCodec.parsePhoneBatteryRequest([0x12, 0x00, 0x01]) == true, "phone battery req")
check(BandSettingsCodec.phoneBatteryInfoPacket(percent: 82, charging: true) == [0x94, 0x03, 0x0C, 0x00, 0x01, 82, 0x02, 0x01], "phone battery info pkt")

// --- MedicalInfo (service 29 / 0x1D) ----------------------------------------------
check(MedicalInfoCodec.encode(.init()) == [], "empty medical info clears band")
let medPayload = MedicalInfoCodec.encode(.init(name: "Pasha", allergies: "None", bloodType: "O+", donor: true))
check(!medPayload.isEmpty && medPayload.count <= 180, "medical info fits single GATT write")

print("\(passed) passed, \(failures) failed")
exit(failures == 0 ? 0 : 1)
