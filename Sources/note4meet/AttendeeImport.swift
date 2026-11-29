import Foundation

// MARK: - E-Mail-Adressen aus dem Kalendereintrag

extension MeetingNote {
    /// Übernimmt neue Adressen als Aufzählungspunkte ans Ende von „Teilnehmer & Kontext“.
    /// Vorhandener Text bleibt unangetastet; schon einmal übernommene Adressen kommen
    /// nicht wieder, auch wenn sie inzwischen gelöscht wurden.
    @discardableResult
    mutating func importAttendees(_ emails: [String]) -> Bool {
        let known = Set(importedEmails.map { $0.lowercased() })
        var seen = known
        let new = emails.filter { seen.insert($0.lowercased()).inserted }
        guard !new.isEmpty else { return false }
        for email in new {
            importedEmails.append(email)
            guard !people.localizedCaseInsensitiveContains(email) else { continue }
            if !people.isEmpty && !people.hasSuffix("\n") { people += "\n" }
            people += Bullets.prefix(level: 0) + email
        }
        return true
    }

    /// Übernommene Adressen, die noch im Text stehen.
    var visibleImportedEmails: [String] {
        importedEmails.filter { people.localizedCaseInsensitiveContains($0) }
    }

    /// Text in „Teilnehmer & Kontext“ ohne die unverändert übernommenen Adresszeilen.
    var ownPeopleText: String {
        let imported = Set(importedEmails.map { $0.lowercased() })
        return people.components(separatedBy: "\n").filter { line in
            let prefix = Bullets.parse(Substring(line))?.prefixLength ?? 0
            let content = line.dropFirst(prefix).trimmingCharacters(in: .whitespaces).lowercased()
            return !imported.contains(content)
        }
        .joined(separator: "\n")
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Ohne eigenen Inhalt muss nichts gespeichert werden – außer der Information,
    /// dass übernommene Adressen gelöscht wurden.
    var canDiscard: Bool {
        isEmpty && visibleImportedEmails.count == importedEmails.count
    }
}

// MARK: - Früheres Feld „Links“

extension MeetingNote {
    /// Verteilt den Inhalt des früheren Felds „Links“: Web-Adressen werden Anhänge,
    /// übriger Text wandert ans Ende der Notizen. Gibt true zurück, wenn sich etwas geändert hat.
    mutating func migrateLegacyLinks() -> Bool {
        guard !legacyLinks.isEmpty else { return false }
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        var rest: [String] = []
        for line in legacyLinks.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            let ns = trimmed as NSString
            let matches = (detector?.matches(in: trimmed, range: NSRange(location: 0, length: ns.length)) ?? [])
                .filter { ["http", "https", "message"].contains($0.url?.scheme?.lowercased() ?? "") }
            guard let first = matches.first else {
                rest.append(trimmed)
                continue
            }
            // Text neben genau einer Adresse wird ihr Titel, sonst bleibt die Zeile in den Notizen erhalten
            let outside = matches.reversed()
                .reduce(trimmed) { ($0 as NSString).replacingCharacters(in: $1.range, with: " ") }
                .trimmingCharacters(in: CharacterSet(charactersIn: " \t:–—-•*()<>[]|,;"))
            if matches.count > 1 && !outside.isEmpty { rest.append(trimmed) }
            for m in matches {
                guard let url = m.url else { continue }
                let isOnly = matches.count == 1 && m == first
                let title = isOnly && !outside.isEmpty ? outside : ns.substring(with: m.range)
                if let a = AttachmentDrop.fromURL(url, name: title), !attachments.contains(where: { $0.link == a.link }) {
                    attachments.append(a)
                } else if isOnly && !outside.isEmpty {
                    // Adresse schon vorhanden: den Text daneben nicht verlieren
                    rest.append(outside)
                }
            }
        }
        let text = rest.joined(separator: "\n")
        if !text.isEmpty && !notes.contains(text) {
            notes += (notes.isEmpty ? "" : (notes.hasSuffix("\n") ? "\n" : "\n\n")) + text
        }
        legacyLinks = ""
        return true
    }
}
