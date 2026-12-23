import Foundation

/// Une release GitHub.
public struct Release: Equatable {
    public let version: String
    public let url: URL

    /// Décode la réponse de `/releases/latest`. `nil` si elle est invalide
    /// ou si le lien ne pointe pas vers github.com.
    public init?(json data: Data) {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tag = json["tag_name"] as? String,
              let page = json["html_url"] as? String
        else { return nil }
        self.init(version: tag.hasPrefix("v") ? String(tag.dropFirst()) : tag, page: page)
    }

    public init?(version: String, page: String) {
        guard let url = URL(string: page), url.scheme == "https", url.host == "github.com" else { return nil }
        self.version = version
        self.url = url
    }

    /// Comparaison composant par composant : 1.10.0 > 1.9.0, et 1.2 == 1.2.0.
    public static func isVersion(_ a: String, newerThan b: String) -> Bool {
        let left = components(a), right = components(b)
        for i in 0..<max(left.count, right.count) {
            let l = i < left.count ? left[i] : 0
            let r = i < right.count ? right[i] : 0
            if l != r { return l > r }
        }
        return false
    }

    private static func components(_ version: String) -> [Int] {
        version.split(separator: ".").map { Int($0.prefix(while: \.isNumber)) ?? 0 }
    }
}
