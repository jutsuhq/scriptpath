import Foundation

enum AppLinks {
    static let appStoreID: String? = "6847059951"

    static let privacy = URL(string: "https://jutsustudio.com/scriptpath/privacy/")!
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!

    static func supportEmail(subject: String) -> URL {
        var mail = URLComponents()
        mail.scheme = "mailto"
        mail.path = "support@jutsustudio.com"
        mail.queryItems = [URLQueryItem(name: "subject", value: subject)]
        return mail.url!
    }

    static var writeReview: URL? {
        appStoreID.flatMap { URL(string: "https://apps.apple.com/app/id\($0)?action=write-review") }
    }
}
