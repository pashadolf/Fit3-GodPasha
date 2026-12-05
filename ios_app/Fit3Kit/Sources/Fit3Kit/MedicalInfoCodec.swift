import Foundation

/// Medical Info codec for SAP Service 29 (`SapService.medicalInfo` / `0x1D`).
/// Must fit in a single GATT write; an empty payload clears medical info on the band.
public enum MedicalInfoCodec {
    public struct MedicalInfo: Equatable, Codable, Sendable {
        public var name: String
        public var conditions: String
        public var allergies: String
        public var medications: String
        public var bloodType: String
        public var notes: String
        public var address: String
        public var donor: Bool

        public var isEmpty: Bool {
            name.isEmpty && conditions.isEmpty && allergies.isEmpty &&
            medications.isEmpty && bloodType.isEmpty && notes.isEmpty &&
            address.isEmpty && !donor
        }

        public init(
            name: String = "",
            conditions: String = "",
            allergies: String = "",
            medications: String = "",
            bloodType: String = "",
            notes: String = "",
            address: String = "",
            donor: Bool = false
        ) {
            self.name = name
            self.conditions = conditions
            self.allergies = allergies
            self.medications = medications
            self.bloodType = bloodType
            self.notes = notes
            self.address = address
            self.donor = donor
        }
    }

    /// Encodes `MedicalInfo` into a compact single-write payload for SAP Service `0x1D`.
    /// Returns an empty array `[]` when `info.isEmpty` (which clears medical info on the band).
    public static func encode(_ info: MedicalInfo, maxBytes: Int = 180) -> [UInt8] {
        guard !info.isEmpty, maxBytes >= 8 else { return [] }
        var out: [UInt8] = [0x01]
        let fields: [(UInt8, String)] = [
            (1, info.name),
            (2, info.bloodType),
            (3, info.conditions),
            (4, info.allergies),
            (5, info.medications),
            (6, info.notes),
            (7, info.address),
        ]
        for (tag, raw) in fields where !raw.isEmpty {
            let remaining = maxBytes - out.count - 2
            guard remaining > 0 else { break }
            let bytes = NotificationCodec.utf8Prefix(raw, maxBytes: min(60, remaining))
            guard !bytes.isEmpty else { continue }
            out += [tag, UInt8(bytes.count)] + bytes
        }
        if info.donor, out.count + 2 <= maxBytes {
            out += [8, 1]
        }
        return out.count > 1 ? out : []
    }
}
