import Foundation

/// The owner's choices for live hints, kept in UserDefaults. The API key is not here:
/// it lives in a key file of its own (`KeyFile`, `HintSettings.keyName`).
public struct HintSettings: Equatable, Sendable {
    /// The hints column of the Live window, and the requests behind it.
    public var enabled: Bool
    /// The decision model that judges each turn of the other side (an OpenRouter model ID).
    public var judgeModel: String
    /// The model that writes the hint (an OpenRouter model ID).
    public var answerModel: String
    /// Free text about the owner: name, work, facts people ask about.
    public var aboutMe: String

    public static let defaultJudgeModel = "baseten/bison-1"
    public static let haiku = "anthropic/claude-haiku-5.5"
    public static let sonnet = "anthropic/claude-sonnet-5.5"
    /// The key file of the OpenRouter API key.
    public static let keyName = "openrouter-api-key"

    static let enabledKey = "hintsEnabled"
    static let judgeKey = "hintsJudgeModel"
    static let answerKey = "hintsModel"
    static let aboutMeKey = "hintsAboutMe"

    public init(enabled: Bool = true, judgeModel: String = HintSettings.defaultJudgeModel,
                answerModel: String = HintSettings.haiku, aboutMe: String = "") {
        self.enabled = enabled
        self.judgeModel = judgeModel
        self.answerModel = answerModel
        self.aboutMe = aboutMe
    }

    /// The model IDs as they are sent: trimmed, the default when the field is empty.
    public var judge: String { Self.clean(judgeModel) ?? Self.defaultJudgeModel }
    public var answer: String { Self.clean(answerModel) ?? Self.haiku }

    private static func clean(_ id: String?) -> String? {
        let id = id?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return id.isEmpty ? nil : id
    }

    public static func load(from defaults: UserDefaults = .standard) -> HintSettings {
        HintSettings(
            enabled: defaults.object(forKey: enabledKey) as? Bool ?? true,
            judgeModel: clean(defaults.string(forKey: judgeKey)) ?? defaultJudgeModel,
            answerModel: clean(defaults.string(forKey: answerKey)) ?? haiku,
            aboutMe: defaults.string(forKey: aboutMeKey) ?? "")
    }

    public func save(to defaults: UserDefaults = .standard) {
        defaults.set(enabled, forKey: Self.enabledKey)
        defaults.set(judgeModel, forKey: Self.judgeKey)
        defaults.set(answerModel, forKey: Self.answerKey)
        defaults.set(aboutMe, forKey: Self.aboutMeKey)
    }
}

/// A model the judge can use: one OpenRouter serves through its Decisions API.
public struct DecisionModel: Equatable, Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }

    /// The default judge, named as OpenRouter's catalogue names it.
    public static let fallback = DecisionModel(id: HintSettings.defaultJudgeModel, name: "Baseten: Bison 1")
    /// The request the judge makes; a model in the catalogue must list it.
    static let endpoint = "/api/alpha/decisions"

    /// The models of OpenRouter's catalogue answer (`GET /api/v1/models?output_modalities=decisions`)
    /// that take the judge's request, in list order; nil when the answer cannot be read.
    /// The catalogue also lists models that only extract data (no Decisions endpoint): left out.
    public static func list(fromCatalogue data: Data) -> [DecisionModel]? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = object["data"] as? [[String: Any]] else { return nil }
        var seen = Set<String>()
        let models = items.compactMap { item -> DecisionModel? in
            guard let id = item["id"] as? String, !id.isEmpty,
                  let endpoints = item["endpoints"] as? [String], endpoints.contains(endpoint),
                  seen.insert(id).inserted else { return nil }
            let name = (item["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? id
            return DecisionModel(id: id, name: name)
        }
        return ordered(models)
    }

    /// The default first, then by name.
    public static func ordered(_ models: [DecisionModel]) -> [DecisionModel] {
        models.sorted { a, b in
            let aDefault = a.id == HintSettings.defaultJudgeModel, bDefault = b.id == HintSettings.defaultJudgeModel
            if aDefault != bDefault { return aDefault }
            return a.name.localizedStandardCompare(b.name) == .orderedAscending
        }
    }
}
