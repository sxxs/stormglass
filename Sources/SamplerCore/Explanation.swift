import Foundation

/// Turns the name of a macOS service into something a user can act on.
struct Explanation: Equatable {
    var title: String?
    var purpose: String?

    private static let pages = Locked<[String: String?]>([:])

    static func of(_ group: Group) -> Explanation {
        if group.kind == .networkDrive {
            return Explanation(purpose: "Files on a server, read or written by macOS")
        }
        guard let name = group.service else { return Explanation() }
        // One scanner per kind of malware, all doing the same job.
        let key = name.hasPrefix("XProtectRemediator") ? "XProtectRemediator" : name
        if let known = SystemServices.table[key] {
            // The title already says what it is, so the usual reason tells more than a description.
            return Explanation(title: known.title, purpose: known.trigger.map { "Often: " + $0 } ?? known.purpose)
        }
        return Explanation(purpose: manPage(name))
    }

    /// The one-line description of a manual page: covers services that the table does not know.
    private static func manPage(_ name: String) -> String? {
        if let known = pages.withLock({ $0[name] }) { return known }
        var result: String?
        for section in ["8", "1"] where result == nil {
            guard let file = FileHandle(forReadingAtPath: "/usr/share/man/man\(section)/\(name).\(section)") else { continue }
            defer { try? file.close() }
            guard let data = try? file.read(upToCount: 32768) else { continue }
            result = summary(ofManPage: String(decoding: data, as: UTF8.self), name: name)
        }
        pages.withLock { $0[name] = .some(result) }
        return result
    }

    static func summary(ofManPage text: String, name: String) -> String? {
        var inName = false
        for line in text.split(separator: "\n") {
            if line.hasPrefix(".Nd ") { return clean(line.dropFirst(4), name: name) }
            if line.hasPrefix(".SH") {
                if inName { return nil }
                inName = line.uppercased().contains("NAME")
            } else if inName, let dash = line.range(of: " \\- ") ?? line.range(of: " - ") {
                return clean(line[dash.upperBound...], name: name)
            }
        }
        return nil
    }

    private static func clean(_ raw: Substring, name: String) -> String? {
        var s = raw.replacingOccurrences(of: "\\-", with: "-").trimmingCharacters(in: .whitespaces)
        while s.hasSuffix(".") { s.removeLast() }
        // Leftover markup, a mere repetition of the name, or more than fits: better no text than that.
        guard !s.isEmpty, s.count <= 64, !s.contains("\\"), s.lowercased() != name.lowercased() else { return nil }
        return s.prefix(1).uppercased() + s.dropFirst()
    }
}
