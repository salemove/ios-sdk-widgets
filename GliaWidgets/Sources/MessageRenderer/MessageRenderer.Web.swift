import Foundation

public extension MessageRenderer {
    /// Message renderer to render HTML-string metadata.
    ///
    /// Cards run in a restricted web view:
    /// - Remote scripts, styles, images, frames and requests are blocked. Inline scripts, inline styles
    ///   and `data:` images work. To let cards use images and requests from your own hosts,
    ///   use ``web(allowedHosts:)``.
    /// - `sendResponse` and `callMobileAction` work only after visitor input in the card: a tap,
    ///   an activation with an assistive technology, a dropdown choice or the Return key. Each input allows one call within 2 seconds, other calls are ignored.
    /// - Frames inside the card can't call `sendResponse` or `callMobileAction`.
    /// - Cookies and other web data are not saved to disk.
    static let webRenderer = web(allowedHosts: [])

    /// Creates a message renderer that works like ``webRenderer`` and also lets cards
    /// load images from the given hosts and send requests to them.
    ///
    /// ```swift
    /// Glia.sharedInstance.setChatMessageRenderer(
    ///     messageRenderer: .web(allowedHosts: ["images.example.com"])
    /// )
    /// ```
    ///
    /// Card script can send anything the visitor enters in the card to an allowed host,
    /// so allow only hosts that you control. Remote scripts, styles and frames stay blocked for every host.
    ///
    /// - Parameter allowedHosts: Exact host names, for example `images.example.com`. They are reached
    ///   over HTTPS on the default port only. Subdomains are not included. Values with a scheme,
    ///   port, path or wildcard are ignored.
    /// - Returns: Message renderer for HTML-string metadata.
    static func web(allowedHosts: [String]) -> MessageRenderer {
        MessageRenderer { message in
            guard let htmlMetadata = try? message.metadata?.decode(HtmlMetadata.self) else { return nil }
            return WebMessageCardView(
                policyProvider: .customResponseCard,
                contentPolicy: .init(allowedHosts: allowedHosts),
                message: message,
                metadata: htmlMetadata,
                environment: .live
            )
        }
    }
}
