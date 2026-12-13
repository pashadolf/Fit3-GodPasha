import Foundation

/// Find My Band codec for SAP Service 2 (`FMDService` / `FindMyDeviceSAPService`).
public enum FindMyBandCodec {
    public static let msgStartAlert = 3
    public static let msgStopAlert = 4

    /// Phone -> Band: Start Find My Band alert (default 180s = 0xB4, callState 0x00 = idle).
    public static func startAlertRequest(alertSeconds: UInt8 = 0xB4, callState: UInt8 = 0x00) -> [UInt8] {
        [
            SAMessage.header(format: SAMessage.formatFixed, type: SAMessage.typeRequest, id: msgStartAlert),
            0x01, alertSeconds,
            0x02, callState,
        ]
    }

    /// Phone -> Band (or Band -> Phone): Stop Find My Band alert (`REASON_OK` = 0x01).
    public static func stopAlertRequest(reason: UInt8 = 0x01) -> [UInt8] {
        [
            SAMessage.header(format: SAMessage.formatFixed, type: SAMessage.typeRequest, id: msgStopAlert),
            0x03, reason,
        ]
    }

    /// Band -> Phone: Parse `FIND_MY_BAND_START_ALERT_RES` (`0x43`).
    public static func parseStartAlertResponse(_ message: [UInt8]) -> (result: UInt8, reason: UInt8)? {
        guard let h = SAMessage.parseHeader(message),
              h.format == SAMessage.formatFixed,
              h.type == SAMessage.typeResponse,
              h.id == msgStartAlert else { return nil }
        var result: UInt8?
        var reason: UInt8?
        var i = 1
        while i + 1 < message.count {
            switch message[i] {
            case 0x00: result = message[i + 1]
            case 0x03: reason = message[i + 1]
            default: break
            }
            i += 2
        }
        guard let r = result else { return nil }
        return (r, reason ?? 0)
    }
}

/// Extended Band Settings codec for SAP Service 11 (`FullSettingService`).
public enum BandSettingsCodec {
    public enum MsgId {
        public static let rtcInfo = 0
        public static let language = 1
        public static let battery = 2
        public static let vibration = 3
        public static let brightness = 5
        public static let display = 6
        public static let displayList = 7
        public static let advancedList = 8
        public static let general = 10
        public static let sleepModeNow = 11
        public static let sleepModeSchedule = 12
        public static let theatreModeNow = 13
        public static let phoneBattery = 20
        public static let fullSettings = 32
        public static let resetBand = 33
        public static let bandWearStatus = 34
        public static let wristDetection = 35
        public static let dndSync = 36
        public static let pressHoldKey = 38
        public static let statusIndicator = 39
        public static let restartBand = 43
    }

    public enum Param {
        public static let brightnessValue = 7
        public static let autoBrightness = 8
        public static let alwaysOnDisplay = 9
        public static let raiseWristWake = 10
        public static let touchWakeUp = 11
        public static let mediaControl = 12
        public static let screenTimeout = 14
        public static let showLastApp = 15
        public static let disconnectionAlert = 16
        public static let doublePress = 17
        public static let statusIndicator = 18
        public static let wristInfo = 20
        public static let buttonPosition = 21
        public static let sleepModeOnOff = 22
        public static let theatreModeOnOff = 27
        public static let dndSyncWithPhone = 36
    }

    public struct BandSettingsSnapshot: Equatable, Sendable {
        public let raiseToWake: Bool?
        public let alwaysOnDisplay: Bool?
        public let autoBrightness: Bool?
        public let brightness: Int?

        public init(
            raiseToWake: Bool? = nil,
            alwaysOnDisplay: Bool? = nil,
            autoBrightness: Bool? = nil,
            brightness: Int? = nil
        ) {
            self.raiseToWake = raiseToWake
            self.alwaysOnDisplay = alwaysOnDisplay
            self.autoBrightness = autoBrightness
            self.brightness = brightness
        }
    }

    public static func setBrightness(_ level: Int) -> [UInt8] {
        let clamped = max(1, min(10, level))
        return SAMessage.fixedRequest(MsgId.brightness, SAMessage.byteParam(Param.brightnessValue, clamped))
    }

    public static func setRaiseToWake(_ enabled: Bool) -> [UInt8] {
        SAMessage.fixedRequest(MsgId.display, SAMessage.byteParam(Param.raiseWristWake, enabled ? 1 : 0))
    }

    public static func setAutoBrightness(_ enabled: Bool) -> [UInt8] {
        SAMessage.fixedRequest(MsgId.display, SAMessage.byteParam(Param.autoBrightness, enabled ? 1 : 0))
    }

    public static func setAlwaysOnDisplay(_ enabled: Bool) -> [UInt8] {
        SAMessage.fixedRequest(MsgId.display, SAMessage.byteParam(Param.alwaysOnDisplay, enabled ? 1 : 0))
    }

    public static func setDndSync(_ enabled: Bool) -> [UInt8] {
        SAMessage.fixedRequest(MsgId.dndSync, SAMessage.byteParam(Param.dndSyncWithPhone, enabled ? 1 : 0))
    }

    public static let restartBandRequest: [UInt8] = SAMessage.fixedRequest(MsgId.restartBand)
    public static let resetBandRequest: [UInt8] = SAMessage.fixedRequest(MsgId.resetBand)

    /// Parses Band -> Phone factory reset acknowledgment (`0x61`, i.e. response to `MsgId.resetBand = 33`).
    public static func isResetAck(_ message: [UInt8]) -> Bool {
        guard let h = SAMessage.parseHeader(message) else { return false }
        return h.type == SAMessage.typeResponse && h.id == MsgId.resetBand
    }

    /// Mode config payload (`8E 01 <mode>`).
    public static func setModeConfig(_ mode: UInt8) -> [UInt8] {
        [0x8E, 0x01, mode]
    }

    /// Parses Band -> Phone phone-battery status request (`12 00 01` or `12 00 00`).
    public static func parsePhoneBatteryRequest(_ message: [UInt8]) -> Bool? {
        guard message.count >= 3, message[0] == 0x12, message[1] == 0x00 else { return nil }
        return message[2] != 0x00
    }

    /// Phone -> Band on SAP Service 11 (`0x0B`): `BatteryProviderInfoSender.sendPhoneBatteryInfo` (`0x94`).
    public static func phoneBatteryInfoPacket(percent: Int, charging: Bool) -> [UInt8] {
        let clamped = max(0, min(100, percent))
        return [0x94, 0x03, 0x0C, 0x00, 0x01, UInt8(clamped), 0x02, charging ? 0x01 : 0x00]
    }
}
