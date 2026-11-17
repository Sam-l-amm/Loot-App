//
//  LogoDev.swift
//  Loot
//

import Foundation

/// Store logos come from Logo.dev's image CDN. Images are hotlinked and never
/// saved into the project or the app bundle.
enum LogoDev {
    /// Publishable key. It ships inside every client build anyway, so it is safe here.
    static let publishableKey = "pk_RQAgo7KeT5aGvd7GD0xAWA"
    /// Commercial projects on the free plan must link back to Logo.dev.
    static let attributionURL = URL(string: "https://logo.dev")!

    /// `size` is the display size in points. `retina=true` doubles the source
    /// resolution, so 64 is served at 128px for sharp logos on iPhone.
    /// `fallback=404` lets StoreLogoView show the chest instead of a monogram.
    static func logoURL(for domain: String, size: Int = 64) -> URL? {
        var components = URLComponents(string: "https://img.logo.dev/\(domain)")
        components?.queryItems = [
            URLQueryItem(name: "token", value: publishableKey),
            URLQueryItem(name: "size", value: String(size)),
            URLQueryItem(name: "retina", value: "true"),
            URLQueryItem(name: "format", value: "png"),
            URLQueryItem(name: "fallback", value: "404")
        ]
        return components?.url
    }
}
