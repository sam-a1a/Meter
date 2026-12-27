import Foundation

enum Connection: String {
    case checking = "Checking"
    case online = "Online"
    case offline = "Offline"

    mutating func record(online: Bool) -> Bool {
        let shouldAlert = !online && self != .offline
        self = online ? .online : .offline
        return shouldAlert
    }
}

enum InternetCheck {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.timeoutIntervalForResource = 3
        return URLSession(configuration: config)
    }()

    static func online() async -> Bool {
        await withTaskGroup(of: Bool.self) { group in
            group.addTask { await probe(apple: true) }
            group.addTask {
                // Avoid a second request when the primary check succeeds quickly.
                do { try await Task.sleep(for: .seconds(1)) } catch { return false }
                return await probe(apple: false)
            }
            for await success in group where success {
                group.cancelAll()
                return true
            }
            return false
        }
    }

    private static func probe(apple: Bool) async -> Bool {
        let url = URL(string: apple ? "https://www.apple.com/library/test/success.html"
                                   : "https://connectivitycheck.gstatic.com/generate_204")!
        guard let (data, response) = try? await session.data(from: url),
              let http = response as? HTTPURLResponse, http.url == url else { return false }
        if apple {
            return http.statusCode == 200 && String(decoding: data, as: UTF8.self).contains("<BODY>Success</BODY>")
        }
        return http.statusCode == 204
    }
}

struct AppTraffic: Identifiable, Equatable {
    let id: String
    var down: Double = 0
    var up: Double = 0
    var total: Double { down + up }
}

struct ProcessSample {
    struct Bytes {
        let received: UInt64
        let sent: UInt64
    }

    let time: TimeInterval
    var counters: [String: Bytes] = [:]

    init(csv: String, time: TimeInterval) {
        self.time = time
        for line in csv.split(whereSeparator: \.isNewline) {
            var fields = line.split(separator: ",")
            guard fields.count >= 3, let sent = UInt64(fields.removeLast()),
                  let received = UInt64(fields.removeLast()) else { continue }
            counters[fields.joined(separator: ",")] = Bytes(received: received, sent: sent)
        }
    }

    func leaders(since prior: Self) -> [AppTraffic] {
        let elapsed = time - prior.time
        guard elapsed > 0 else { return [] }
        var apps = [String: AppTraffic]()
        for (key, bytes) in counters {
            guard let old = prior.counters[key], bytes.received >= old.received,
                  bytes.sent >= old.sent, bytes.received > old.received || bytes.sent > old.sent else { continue }
            // Filter before ranking so hidden processes never occupy a slot.
            let process = key.lastIndex(of: ".").map { String(key[..<$0]) } ?? key
            guard !Self.excluded(process) else { continue }
            let name = Self.displayName(key)
            guard !Self.excluded(name) else { continue }
            apps[name, default: AppTraffic(id: name)].down += Double(bytes.received - old.received) / elapsed
            apps[name, default: AppTraffic(id: name)].up += Double(bytes.sent - old.sent) / elapsed
        }
        return Array(apps.values.sorted {
            $0.total == $1.total ? $0.id < $1.id : $0.total > $1.total
        }.prefix(3))
    }

    private static func excluded(_ name: String) -> Bool {
        let lower = name.lowercased()
        return lower == "meter" || lower.hasPrefix("proton") ||
            lower.hasPrefix("ch.proton") || lower.hasPrefix("me.proton")
    }

    // nettop abbreviates process names. Group helpers inside the outer app bundle.
    private static func displayName(_ key: String) -> String {
        guard let dot = key.lastIndex(of: "."), let pid = Int32(key[key.index(after: dot)...]) else { return key }
        var buffer = [UInt8](repeating: 0, count: 4096)
        let count = proc_pidpath(pid, &buffer, UInt32(buffer.count))
        guard count > 0 else { return String(key[..<dot]) }
        let path = String(decoding: buffer.prefix(Int(count)), as: UTF8.self)
        if let app = path.split(separator: "/").first(where: { $0.hasSuffix(".app") }) {
            return String(app.dropLast(4))
        }
        let executable = URL(fileURLWithPath: path)
        let bundle = executable.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        if bundle.pathExtension == "systemextension",
           let name = Bundle(url: bundle)?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String {
            return name
        }
        return executable.lastPathComponent
    }

    static func read() async -> Self? {
        await Task.detached(priority: .utility) { () -> Self? in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/nettop")
            process.arguments = ["-P", "-t", "external", "-L", "1", "-n", "-x", "-J", "bytes_in,bytes_out"]
            let pipe = Pipe()
            process.standardOutput = pipe
            do { try process.run() } catch { return nil }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return nil }
            return Self(csv: String(decoding: data, as: UTF8.self), time: ProcessInfo.processInfo.systemUptime)
        }.value
    }
}
