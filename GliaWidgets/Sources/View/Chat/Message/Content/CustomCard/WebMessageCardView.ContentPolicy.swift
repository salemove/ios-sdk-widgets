import Foundation

extension WebMessageCardView {
    /// Content Security Policy enforced on the card HTML.
    struct ContentPolicy {
        private let allowedOrigins: [String]

        /// - Parameter allowedHosts: Hosts that cards may load images from and send requests to.
        ///   Anything other than a plain host name is ignored, because the hosts become part of the policy text.
        init(allowedHosts: [String]) {
            allowedOrigins = allowedHosts
                .filter(Self.isHostName)
                .map { "https://\($0.lowercased())" }
        }

        var value: String {
            var directives = [
                "default-src 'none'",
                "style-src 'unsafe-inline'",
                "script-src 'unsafe-inline'",
                (["img-src data:"] + allowedOrigins).joined(separator: " ")
            ]
            if !allowedOrigins.isEmpty {
                directives.append((["connect-src"] + allowedOrigins).joined(separator: " "))
            }
            return directives.joined(separator: "; ")
        }

        /// Puts the policy ahead of all card markup, so that nothing in the card is parsed without it.
        /// A leading doctype has to stay first, otherwise the card would switch to quirks mode and change its height.
        func applied(to html: String) -> String {
            let meta = "<meta http-equiv=\"Content-Security-Policy\" content=\"\(value)\">"
            let scalars = html.unicodeScalars
            let contentStart = Self.endOfLeadingDoctype(in: scalars) ?? scalars.startIndex
            return String(scalars[..<contentStart]) + meta + String(scalars[contentStart...])
        }
    }
}

private extension WebMessageCardView.ContentPolicy {
    static let doctypePrefix = "<!doctype"
    static let htmlWhitespace: Set<Unicode.Scalar> = ["\t", "\n", "\u{0C}", "\r", " "]

    static func isHostName(_ host: String) -> Bool {
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        return labels.allSatisfy { label in
            !label.isEmpty
                && !label.hasPrefix("-")
                && !label.hasSuffix("-")
                && label.unicodeScalars.allSatisfy(isHostNameScalar)
        }
    }

    static func isHostNameScalar(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar {
        case "a"..."z", "A"..."Z", "0"..."9", "-":
            return true
        default:
            return false
        }
    }

    // Works on scalars like the HTML tokenizer does: a combining character
    // after `>` must not move the policy behind card content.
    static func endOfLeadingDoctype(in html: String.UnicodeScalarView) -> String.Index? {
        let trimmed = html.drop(while: htmlWhitespace.contains)
        guard
            String(trimmed.prefix(doctypePrefix.count)).lowercased() == doctypePrefix,
            let closingBracket = trimmed.firstIndex(of: ">")
        else { return nil }
        return html.index(after: closingBracket)
    }
}
