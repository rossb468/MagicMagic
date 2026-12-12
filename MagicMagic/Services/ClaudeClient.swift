import Foundation

/// Minimal Anthropic Messages API client. Forces a tool call so the reply is structured JSON.
struct ClaudeClient {
    let apiKey: String
    let model: String

    private static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

    private static let tool: [String: Any] = [
        "name": "submit_picks",
        "description": "Report the cards in the current booster and the top 3 picks.",
        "input_schema": [
            "type": "object",
            "properties": [
                "pack_number": [
                    "type": "integer",
                    "description": "Pack number shown on screen (1-3), if visible.",
                ],
                "pick_number": [
                    "type": "integer",
                    "description": "Pick number shown on screen, if visible.",
                ],
                "pack_cards": [
                    "type": "array",
                    "items": ["type": "string"],
                    "description": "Every card in the current booster, exact English names.",
                ],
                "pool_cards_visible": [
                    "type": "array",
                    "items": ["type": "string"],
                    "description": "Already-drafted cards visible on screen, if any.",
                ],
                "picks": [
                    "type": "array",
                    "maxItems": 3,
                    "description": "Top picks from the current booster, best first.",
                    "items": [
                        "type": "object",
                        "properties": [
                            "card": ["type": "string"],
                            "reason": ["type": "string", "description": "15 words or fewer."],
                        ],
                        "required": ["card", "reason"],
                    ],
                ],
                "notes": [
                    "type": "string",
                    "description": "One short line on signals or what the pool needs.",
                ],
            ],
            "required": ["pack_cards", "picks"],
        ],
    ]

    func analyze(
        imageJPEG: Data,
        systemPrompt: String,
        ratingsBlock: String?,
        userText: String
    ) async throws -> PackAnalysis {
        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 90
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "content-type")

        var system: [[String: Any]] = [["type": "text", "text": systemPrompt]]
        if let ratingsBlock {
            system.append(["type": "text", "text": ratingsBlock])
        }
        // Cache the system prompt + ratings so each pick only pays for the screenshot.
        system[system.count - 1]["cache_control"] = ["type": "ephemeral"]

        let body: [String: Any] = [
            "model": model,
            "max_tokens": 1500,
            "system": system,
            "tools": [Self.tool],
            "tool_choice": ["type": "tool", "name": "submit_picks"],
            "messages": [
                [
                    "role": "user",
                    "content": [
                        [
                            "type": "image",
                            "source": [
                                "type": "base64",
                                "media_type": "image/jpeg",
                                "data": imageJPEG.base64EncodedString(),
                            ],
                        ],
                        ["type": "text", "text": userText],
                    ],
                ],
            ],
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            throw AppError(Self.errorMessage(status: status, data: data))
        }

        guard
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let content = json["content"] as? [[String: Any]],
            let toolUse = content.first(where: { ($0["type"] as? String) == "tool_use" }),
            let input = toolUse["input"]
        else {
            throw AppError("Claude's reply didn't include any picks.")
        }

        let inputData = try JSONSerialization.data(withJSONObject: input)
        var analysis = try JSONDecoder().decode(PackAnalysis.self, from: inputData)
        analysis.picks = Array(analysis.picks.prefix(3))
        return analysis
    }

    private static func errorMessage(status: Int, data: Data) -> String {
        let apiMessage = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])
            .flatMap { ($0["error"] as? [String: Any])?["message"] as? String }
        switch status {
        case 401: return "The API key was rejected. Check it in Settings."
        case 429: return "Rate limited by the API. Wait a moment and try again."
        case 529: return "Claude is overloaded right now. Try again in a moment."
        default: return "API error \(status): \(apiMessage ?? "unknown error")"
        }
    }
}
