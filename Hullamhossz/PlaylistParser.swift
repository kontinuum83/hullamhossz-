import Foundation

/// Szövegből (txt, m3u, pls) csatornákat olvas ki.
enum PlaylistParser {

    static func parse(_ rawText: String) -> [Channel] {
        let text = rawText
            .replacingOccurrences(of: "\u{FEFF}", with: "")
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = text.components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }

        if lines.contains(where: { $0.lowercased() == "[playlist]" || $0.lowercased().hasPrefix("file1=") }) {
            return parsePLS(lines)
        }
        if lines.contains(where: { $0.uppercased().hasPrefix("#EXTINF") }) {
            return parseM3U(lines)
        }
        return parseSimple(lines)
    }

    // MARK: - Egyszerű txt:  Név | link | videó | logó-link

    private static func parseSimple(_ lines: [String]) -> [Channel] {
        var result: [Channel] = []
        var currentGroup = ""
        for line in lines {
            if line.isEmpty || line.hasPrefix("#") || line.hasPrefix("//") { continue }
            if line.hasPrefix("[") && line.hasSuffix("]") && !line.contains("://") {
                currentGroup = String(line.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
                continue
            }
            if let channel = parseSimpleLine(line, group: currentGroup) {
                result.append(channel)
            }
        }
        return result
    }

    private static func parseSimpleLine(_ line: String, group: String) -> Channel? {
        var name = ""
        var streamURL = ""
        var logo = ""
        var forcedKind: ChannelKind?

        if line.contains("|") {
            let parts = line.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            for part in parts where !part.isEmpty {
                if isURL(part) {
                    if streamURL.isEmpty {
                        streamURL = part
                    } else if logo.isEmpty {
                        logo = part
                    }
                } else if let kind = kindKeyword(part) {
                    forcedKind = kind
                } else if name.isEmpty {
                    name = part
                }
            }
        } else {
            guard let range = line.range(of: "https?://", options: [.regularExpression, .caseInsensitive]) else {
                return nil
            }
            let before = String(line[..<range.lowerBound])
            let rest = String(line[range.lowerBound...])
            let urlPart = rest.split(whereSeparator: { $0 == " " || $0 == "\t" }).first.map { String($0) } ?? rest
            streamURL = urlPart
            name = before.trimmingCharacters(in: CharacterSet(charactersIn: " \t-–:;,="))
        }

        guard !streamURL.isEmpty else { return nil }
        if name.isEmpty { name = nameFromURL(streamURL) }
        let kind = forcedKind ?? guessKind(streamURL)
        let finalGroup = group.isEmpty ? groupFromURL(streamURL) : group
        return Channel(name: name, url: streamURL, kind: kind, group: finalGroup, logoURL: logo)
    }

    // MARK: - M3U

    private static func parseM3U(_ lines: [String]) -> [Channel] {
        var result: [Channel] = []
        var pendingName = ""
        var pendingLogo = ""
        var pendingGroup = ""
        var pendingIsTV = false

        for line in lines {
            if line.uppercased().hasPrefix("#EXTINF") {
                pendingName = extinfName(line)
                pendingLogo = attribute("tvg-logo", in: line)
                pendingGroup = attribute("group-title", in: line)
                pendingIsTV = line.lowercased().contains("tvg-")
                continue
            }
            if line.isEmpty || line.hasPrefix("#") { continue }
            guard isURL(line) else { continue }

            let name = pendingName.isEmpty ? nameFromURL(line) : pendingName
            let kind: ChannelKind = pendingIsTV ? .video : guessKind(line)
            let group = pendingGroup.isEmpty ? groupFromURL(line) : pendingGroup
            result.append(Channel(name: name, url: line, kind: kind, group: group, logoURL: pendingLogo))

            pendingName = ""
            pendingLogo = ""
            pendingGroup = ""
            pendingIsTV = false
        }
        return result
    }

    private static func extinfName(_ line: String) -> String {
        var inQuotes = false
        for index in line.indices {
            let char = line[index]
            if char == "\"" {
                inQuotes.toggle()
            } else if char == "," && !inQuotes {
                return String(line[line.index(after: index)...]).trimmingCharacters(in: .whitespaces)
            }
        }
        return ""
    }

    private static func attribute(_ key: String, in line: String) -> String {
        guard let start = line.range(of: key + "=\"", options: .caseInsensitive) else { return "" }
        let rest = line[start.upperBound...]
        guard let end = rest.firstIndex(of: "\"") else { return "" }
        return String(rest[..<end])
    }

    // MARK: - PLS (a DI.FM ilyet ad)

    private static func parsePLS(_ lines: [String]) -> [Channel] {
        var files: [Int: String] = [:]
        var titles: [Int: String] = [:]

        for line in lines {
            guard let eq = line.firstIndex(of: "=") else { continue }
            let key = String(line[..<eq]).lowercased()
            let value = String(line[line.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
            if key.hasPrefix("file"), let number = Int(String(key.dropFirst(4))) {
                files[number] = value
            } else if key.hasPrefix("title"), let number = Int(String(key.dropFirst(5))) {
                titles[number] = value
            }
        }

        var result: [Channel] = []
        var seenNames = Set<String>()
        for number in files.keys.sorted() {
            guard let url = files[number], isURL(url) else { continue }
            let group = groupFromURL(url)
            var name = titles[number] ?? ""
            if !group.isEmpty, let dash = name.range(of: " - ") {
                name = String(name[dash.upperBound...])
            }
            if name.isEmpty { name = nameFromURL(url) }

            // A pls-ben ugyanaz a csatorna több tükörszerverrel is szerepelhet.
            let key = name.lowercased()
            if seenNames.contains(key) { continue }
            seenNames.insert(key)

            result.append(Channel(name: name, url: url, kind: guessKind(url), group: group))
        }
        return result
    }

    // MARK: - Segédek

    static func isURL(_ text: String) -> Bool {
        let lower = text.lowercased()
        return lower.hasPrefix("http://") || lower.hasPrefix("https://")
    }

    private static func kindKeyword(_ text: String) -> ChannelKind? {
        switch text.lowercased() {
        case "video", "videó", "tv", "film":
            return .video
        case "audio", "rádió", "radio", "zene":
            return .audio
        default:
            return nil
        }
    }

    static func guessKind(_ urlString: String) -> ChannelKind {
        guard let url = URL(string: urlString) else { return .audio }
        let ext = url.pathExtension.lowercased()
        if ["m3u8", "mp4", "m4v", "mov", "ts", "mkv", "webm"].contains(ext) { return .video }
        // Tipikus IPTV-linkek (Xtream: /live/…, /movie/…, /series/…; vagy output=ts, type=m3u)
        let lower = urlString.lowercased()
        let iptvHints = ["/live/", "/movie/", "/series/", "/play/", "/hls/", "output=ts", "output=m3u8", "mpegts", "type=m3u"]
        if iptvHints.contains(where: { lower.contains($0) }) { return .video }
        if let host = url.host?.lowercased(), host.contains("youtube") || host.contains("youtu.be") {
            return .video
        }
        return .audio
    }

    static func nameFromURL(_ urlString: String) -> String {
        guard let url = URL(string: urlString) else { return urlString }
        var base = url.deletingPathExtension().lastPathComponent
        if base.isEmpty || base == "/" { base = url.host ?? urlString }
        for suffix in ["_hi", "_low", "_med", "_aacp", "_aac", "_mp3", "_64", "_128", "_320"] {
            if base.lowercased().hasSuffix(suffix) {
                base = String(base.dropLast(suffix.count))
            }
        }
        let spaced = base
            .replacingOccurrences(of: "_", with: " ")
            .replacingOccurrences(of: "-", with: " ")
        return spaced
            .split(separator: " ")
            .map { $0.prefix(1).uppercased() + String($0.dropFirst()) }
            .joined(separator: " ")
    }

    static func groupFromURL(_ urlString: String) -> String {
        guard let host = URL(string: urlString)?.host?.lowercased() else { return "" }
        let known: [(String, String)] = [
            ("di.fm", "DI.FM"),
            ("zenradio", "ZenRadio"),
            ("classicalradio", "ClassicalRadio"),
            ("radiotunes", "RadioTunes"),
            ("jazzradio", "JazzRadio"),
            ("rockradio", "RockRadio"),
        ]
        for (key, label) in known where host.contains(key) {
            return label
        }
        return ""
    }
}
