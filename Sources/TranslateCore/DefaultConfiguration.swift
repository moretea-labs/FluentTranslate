import Foundation

public extension AppConfiguration {
    static var `default`: AppConfiguration {
        let providers: [ProviderConfiguration] = [
            ProviderConfiguration(
                id: "local-dictionary",
                displayName: "本地词典",
                kind: .local,
                baseURL: "",
                enabled: true,
                credentialSource: .local,
                capabilities: [.dictionary, .translation, .explanation],
                timeoutSeconds: 1
            ),
            ProviderConfiguration(
                id: "apple-system",
                displayName: "Apple 系统翻译",
                kind: .appleSystem,
                baseURL: "",
                enabled: false,
                credentialSource: .local,
                capabilities: [.translation],
                timeoutSeconds: 15
            ),
            ProviderConfiguration(
                id: "google-web",
                displayName: "Google 网页翻译",
                kind: .googleWeb,
                baseURL: "https://translate.googleapis.com/translate_a/single",
                enabled: true,
                credentialSource: .builtIn,
                capabilities: [.translation],
                timeoutSeconds: 8
            ),
            ProviderConfiguration(
                id: "mymemory-public",
                displayName: "MyMemory",
                kind: .myMemory,
                baseURL: "https://api.mymemory.translated.net/get",
                enabled: true,
                credentialSource: .builtIn,
                capabilities: [.translation],
                timeoutSeconds: 8,
                options: ["contactEmail": ""]
            ),
            ProviderConfiguration(
                id: "deepl-user",
                displayName: "DeepL",
                kind: .deepL,
                baseURL: "https://api-free.deepl.com/v2/translate",
                enabled: false,
                credentialSource: .userConfigured,
                secretReference: "provider.deepl-user.apiKey",
                capabilities: [.translation, .contextualTranslation],
                timeoutSeconds: 15,
                options: [
                    "accountType": DeepLAccountType.free.rawValue,
                    "modelType": "prefer_quality_optimized"
                ]
            ),
            ProviderConfiguration(
                id: "libretranslate-user",
                displayName: "LibreTranslate",
                kind: .libreTranslate,
                baseURL: "https://libretranslate.com/translate",
                enabled: false,
                credentialSource: .userConfigured,
                secretReference: "provider.libretranslate-user.apiKey",
                capabilities: [.translation],
                timeoutSeconds: 15
            ),
            ProviderConfiguration(
                id: "openai-compatible-user",
                displayName: "OpenAI 兼容服务",
                kind: .openAICompatible,
                baseURL: "https://api.openai.com/v1/chat/completions",
                enabled: false,
                credentialSource: .userConfigured,
                secretReference: "provider.openai-compatible-user.apiKey",
                model: "",
                capabilities: [.contextualTranslation, .dailyExpression, .teamsExpression, .emailExpression, .explanation],
                timeoutSeconds: 30
            )
        ]

        return AppConfiguration(
            defaultPresetID: "local-first",
            accurateProviderID: "deepl-user",
            cacheEnabled: true,
            presets: [
                TranslationPreset(
                    id: "local-first",
                    displayName: "本地优先",
                    localFirst: true,
                    fallbackEnabled: true,
                    providerOrder: ["google-web", "mymemory-public", "apple-system"]
                ),
                TranslationPreset(
                    id: "free-fast",
                    displayName: "免费极速",
                    localFirst: false,
                    fallbackEnabled: true,
                    providerOrder: ["google-web", "mymemory-public", "libretranslate-user"]
                ),
                TranslationPreset(
                    id: "recommended-quality",
                    displayName: "推荐质量",
                    localFirst: true,
                    fallbackEnabled: true,
                    providerOrder: ["deepl-user", "google-web", "mymemory-public"]
                )
            ],
            expressionRouting: ExpressionRouting(
                dailyProviderID: "openai-compatible-user",
                teamsProviderID: "openai-compatible-user",
                emailProviderID: "openai-compatible-user"
            ),
            providers: providers
        )
    }

    /// Migrate the prior stock preset without changing custom provider choices.
    mutating func addNativeTranslationIfNeeded() -> Bool {
        guard !providers.contains(where: { $0.id == "apple-system" }),
              let native = Self.default.providers.first(where: { $0.id == "apple-system" }) else {
            return false
        }
        providers.append(native)
        if let index = presets.firstIndex(where: {
            $0.id == "local-first" && !$0.providerOrder.contains("apple-system")
                && ($0.providerOrder == ["mymemory-public"] || $0.providerOrder == ["google-web", "mymemory-public"])
        }) {
            presets[index].providerOrder.append("apple-system")
        }
        return true
    }

    /// Add free Google Web translation and upgrade stock presets without clobbering custom routes.
    mutating func addGoogleWebTranslationIfNeeded() -> Bool {
        guard !providers.contains(where: { $0.id == "google-web" }),
              let googleWeb = Self.default.providers.first(where: { $0.id == "google-web" }) else {
            return false
        }
        if let myMemoryIndex = providers.firstIndex(where: { $0.id == "mymemory-public" }) {
            providers.insert(googleWeb, at: myMemoryIndex)
        } else {
            providers.append(googleWeb)
        }

        if let index = presets.firstIndex(where: { $0.id == "local-first" }) {
            let order = presets[index].providerOrder
            if order == ["apple-system", "mymemory-public"] {
                presets[index].providerOrder = ["google-web", "mymemory-public", "apple-system"]
            } else if order == ["mymemory-public"] {
                presets[index].providerOrder = ["google-web", "mymemory-public"]
            }
        }
        if let index = presets.firstIndex(where: {
            $0.id == "free-fast" && $0.providerOrder == ["mymemory-public", "libretranslate-user"]
        }) {
            presets[index].providerOrder = ["google-web", "mymemory-public", "libretranslate-user"]
        }
        if let index = presets.firstIndex(where: {
            $0.id == "recommended-quality" && $0.providerOrder == ["deepl-user", "mymemory-public"]
        }) {
            presets[index].providerOrder = ["deepl-user", "google-web", "mymemory-public"]
        }
        return true
    }
}
