import Foundation
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

/// What a room QR code carries: idice://join?h=IP&p=PORT&c=CODE&n=HOST[&s=SSID&k=PASS&t=wpa2|sae]
/// The Wi-Fi part is present when an Android host opened a phone hotspot. Same format on Android.
struct Invite {
    let host: String
    let port: Int
    let code: String
    let hostName: String
    var ssid: String? = nil
    var pass: String? = nil
    var security: String? = nil

    var url: String {
        var c = URLComponents()
        c.scheme = "idice"; c.host = "join"
        var q = [URLQueryItem(name: "h", value: host), URLQueryItem(name: "p", value: String(port)),
                 URLQueryItem(name: "c", value: code), URLQueryItem(name: "n", value: hostName)]
        if let s = ssid, !s.isEmpty {
            q += [URLQueryItem(name: "s", value: s), URLQueryItem(name: "k", value: pass ?? ""),
                  URLQueryItem(name: "t", value: security ?? "wpa2")]
        }
        c.queryItems = q
        // Android decodes '+' in a query as a space, so encode it explicitly
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return c.string ?? ""
    }

    static func parse(_ text: String?) -> Invite? {
        guard let t = text?.trimmingCharacters(in: .whitespacesAndNewlines),
              let c = URLComponents(string: t), c.scheme == "idice", c.host == "join" else { return nil }
        func v(_ n: String) -> String? { c.queryItems?.first { $0.name == n }?.value }
        guard let h = v("h"), let p = Int(v("p") ?? "") else { return nil }
        let s = v("s")
        return Invite(host: h, port: p, code: v("c") ?? "", hostName: v("n") ?? "房主",
                      ssid: (s?.isEmpty ?? true) ? nil : s, pass: v("k"), security: v("t"))
    }
}

/// This phone's LAN IPv4: the Personal Hotspot bridge (bridge100) if it's on, else Wi-Fi (en0).
/// With `hotspot`, the Personal Hotspot address — iPhone's hotspot gateway is always 172.20.10.1,
/// and bridge100 only appears once someone has joined.
func localIPv4(hotspot: Bool = false) -> String? {
    var found: [String: String] = [:]
    var ifaddr: UnsafeMutablePointer<ifaddrs>?
    guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
    defer { freeifaddrs(ifaddr) }
    for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
        let ifa = ptr.pointee
        guard let sa = ifa.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET),
              (ifa.ifa_flags & UInt32(IFF_UP)) != 0, (ifa.ifa_flags & UInt32(IFF_LOOPBACK)) == 0 else { continue }
        var buf = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        if getnameinfo(sa, socklen_t(sa.pointee.sa_len), &buf, socklen_t(buf.count), nil, 0, NI_NUMERICHOST) == 0 {
            found[String(cString: ifa.ifa_name)] = String(cString: buf)
        }
    }
    if hotspot { return found["bridge100"] ?? "172.20.10.1" }
    return found["bridge100"] ?? found["en0"] ?? found.first(where: { $0.key.hasPrefix("en") })?.value
}

/// A crisp QR code.
struct QRImage: View {
    let text: String
    var body: some View {
        if let img = Self.make(text) {
            Image(uiImage: img).interpolation(.none).resizable().scaledToFit()
        } else {
            Color.white
        }
    }
    static func make(_ s: String) -> UIImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(s.utf8)
        f.correctionLevel = "M"
        guard let out = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 10, y: 10)),
              let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}
