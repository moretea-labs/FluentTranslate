import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Free Google Web translation endpoint (`client=gtx`); requires no API key.
public final class GoogleWebTranslationProvider: TranslationProvider {
    public let configuration: ProviderConfiguration
    private let httpClient: HTTPClientProtocol

    public init(configuration: ProviderConfiguration, httpClient: HTTPClientProtocol) {
        self.configuration = configuration
        self.httpClient = httpClient
    }

    public func translate(_ request: TranslationRequest) async throws -> TranslationResult {
        guard configuration.enabled else {
            throw TranslationError.providerDisabled(configuration.displayName)
        }
        guard var components = URLComponents(string: configuration.baseURL) else {
            throw TranslationError.invalidURL(configuration.baseURL)
        }

        let source = Self.mapLanguageCode(request.sourceLanguage, allowAuto: true)
        let target = Self.mapLanguageCode(request.targetLanguage, allowAuto: false)

        components.queryItems = [
            URLQueryItem(name: "client", value: "gtx"),
            URLQueryItem(name: "sl", value: source),
            URLQueryItem(name: "tl", value: target),
            URLQueryItem(name: "dt", value: "t"),
            URLQueryItem(name: "q", value: request.text)
        ]

        guard let url = components.url else {
            throw TranslationError.invalidURL(configuration.baseURL)
        }

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = "GET"
        urlRequest.timeoutInterval = configuration.timeoutSeconds
        urlRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        urlRequest.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)", forHTTPHeaderField: "User-Agent")
        configuration.customHeaders.forEach { urlRequest.setValue($0.value, forHTTPHeaderField: $0.key) }

        let startedAt = Date()
        let (data, response) = try await httpClient.data(for: urlRequest)
        guard (200..<300).contains(response.statusCode) else {
            throw TranslationError.remoteError(
                statusCode: response.statusCode,
                message: HTTPUtilities.decodeErrorMessage(from: data)
            )
        }

        let parsed = try Self.parseResponse(data)
        return TranslationResult(
            sourceText: request.text,
            translatedText: parsed.translatedText,
            sourceLanguage: request.sourceLanguage == "auto" ? (parsed.detectedSourceLanguage ?? request.sourceLanguage) : request.sourceLanguage,
            targetLanguage: request.targetLanguage,
            providerID: configuration.id,
            providerName: configuration.displayName,
            providerKind: configuration.kind,
            credentialSource: configuration.credentialSource,
            latencyMilliseconds: Int(Date().timeIntervalSince(startedAt) * 1000)
        )
    }

    static func mapLanguageCode(_ code: String, allowAuto: Bool) -> String {
        let normalized = code.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch normalized {
        case "", "auto":
            return allowAuto ? "auto" : "zh-CN"
        case "zh", "zh-cn", "zh-hans", "zh_cn":
            return "zh-CN"
        case "zh-tw", "zh-hk", "zh-hant", "zh_tw":
            return "zh-TW"
        default:
            return normalized
        }
    }

    static func parseResponse(_ data: Data) throws -> (translatedText: String, detectedSourceLanguage: String?) {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [Any],
              let segments = root.first as? [Any] else {
            throw TranslationError.invalidResponse("Google 网页翻译返回格式无法解析")
        }

        var parts: [String] = []
        for segment in segments {
            if let pair = segment as? [Any], let text = pair.first as? String, !text.isEmpty {
                parts.append(text)
            }
        }

        let translated = parts.joined()
        guard !translated.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw TranslationError.invalidResponse("Google 网页翻译返回内容为空")
        }

        let detected = root.count > 2 ? (root[2] as? String) : nil
        return (translated, detected)
    }
}
