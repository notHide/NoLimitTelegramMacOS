import Cocoa

public final class ApiEnvironment {
    public static var apiId:Int32 {
        return 9
    }
    public static var apiHash:String {
        return "3975f648bb682ee889f35483bc618d1c"
    }
    
    public static var bundleId: String {
        return "ru.keepcoder.Telegram"
    }
    public static var teamId: String {
        return "6N38VWS5BX"
    }
    
    
    
    public static var containerURL: URL? {
        guard let containerUrl = legacyContainerURL?.appendingPathComponent(prefix) else {
            return nil
        }
        try? FileManager.default.createDirectory(at: containerUrl, withIntermediateDirectories: true, attributes: nil)
        return containerUrl
    }
    
    public static func migrate() {
    }
    
    public static var legacyContainerURL: URL? {
        guard let supportUrl = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let containerUrl = supportUrl.appendingPathComponent("Hidegram", isDirectory: true)
        try? FileManager.default.createDirectory(at: containerUrl, withIntermediateDirectories: true, attributes: nil)
        return containerUrl
    }
    
    public static var group: String {
        return teamId + "." + bundleId
    }
    
    public static var appData: Data {
        let apiData = evaluateApiData() ?? ""
        let dict:[String: String] = ["bundleId": bundleId, "data": apiData]
        return try! JSONSerialization.data(withJSONObject: dict, options: [])
    }
    public static var language: String {
        return "macos"
    }
    
    public static var isolatedTestProfile: String? {
        guard Configuration.value(for: .source) == "DEBUG", let value = ProcessInfo.processInfo.environment["TG_ISOLATED_PROFILE"], !value.isEmpty, value.count <= 32 else {
            return nil
        }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyz0123456789-")
        guard value.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            return nil
        }
        return value
    }

    public static var keychainScope: String? {
        return ApiEnvironment.prefix
    }

    public static var prefixList:[String] {
        return ["debug", "stable", "appstore", "beta", "hidegram"]
    }
    
    public static var prefix: String {
        if let profile = isolatedTestProfile {
            return "debug-" + profile
        }
        return "hidegram"
    }
    
    public static var version: String {
        var suffix: String = ""
        
        suffix = Configuration.value(for: .source) ?? "DEBUG"
        let shortVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] ?? ""
        return "\(shortVersion) \(suffix)"
    }
    
}



