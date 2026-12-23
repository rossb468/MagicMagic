import Foundation

/// Minimal Anthropic Messages API client. Every call forces a tool so the reply is structured JSON.
struct ClaudeClient {
    let apiKey: String
    let model: String

    private static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

    // MARK: - Pick advice

    func analyze(
        imageJPEG: Data,
        systemPrompt: String,
        ratingsBlock: String?,
        userText: String
    ) async throws -> PackAnalysis {
        let input = try await callTool(
            Self.pickTool,
            maxTokens: 1500,
            systemPrompt: systemPrompt,
            ratingsBlock: ratingsBlock,
            imageJPEG: imageJPEG,
            userText: userText
        )
        var analysis = try JSONDecoder().decode(PackAnalysis.self, from: input)
        analysis.picks = Array(analysis.picks.prefix(3))
        return analysis
    }

    // MARK: - Deckbuilding

    func buildDeck(
        imageJPEG: Data?,
        systemPrompt: String,
        ratingsBlock: String?,
        userText: String
    ) async throws -> DeckSuggestion {
        let input = try await callTool(
            Self.deckTool,
            maxTokens: 3000,
            systemPrompt: systemPrompt,
            ratingsBlock: ratingsBlock,
            imageJPEG: imageJPEG,
            userText: userText
        )
        return try JSONDecoder().decode(DeckSuggestion.self, from: input)
    }

    // MARK: - Request

    /// Sends one request that must answer with `tool`, and returns the tool's input as JSON data.
    private func callTool(
        _ tool: [String: Any],
        maxTokens: Int,
        systemPrompt: String,
        ratingsBlock: String?,
        imageJPEG: Data?,
        userText: String
    ) async throws -> Data {
        let toolName = tool["name"] as? String ?? ""

        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "content-type")

        var system: [[String: Any]] = [["type": "text", "text": systemPrompt]]
        if let ratingsBlock {
            system.append(["type": "text", "text": ratingsBlock])
        }
        // Cache the system prompt + ratings so repeat calls only pay for what's new.
        system[system.count - 1]["cache_control"] = ["type": "ephemeral"]

        var content: [[String: Any]] = []
        if let imageJPEG {
            content.append([
                "type": "image",
                "source": [
                    "type": "base64",
                    "media_type": "image/jpeg",
                    "data": imageJPEG.base64EncodedString(),
                ],
            ])
        }
        content.append(["type": "text", "text": userText])

        let body: [String: Any] = [
            "model": model,
            "max_tokens": maxTokens,
            "system": system,
            "tools": [tool],
            "tool_choice": ["type": "tool", "name": toolName],
            "messages": [["role": "user", "content": content]],
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            throw AppError(Self.errorMessage(status: status, data: data))
        }

        guard
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let blocks = json["content"] as? [[String: Any]],
            let toolUse = blocks.first(where: { ($0["type"] as? String) == "tool_use" }),
            let input = toolUse["input"]
        else {
            throw AppError("Claude's reply came back empty.")
        }
        return try JSONSerialization.data(withJSONObject: input)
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

    // MARK: - Tool schemas

    private static let pickTool: [String: Any] = [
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

    private static let deckCardSchema: [String: Any] = [
        "type": "object",
        "properties": [
            "card": ["type": "string", "description": "Exact English card name."],
            "count": ["type": "integer", "minimum": 1],
        ],
        "required": ["card", "count"],
    ]

    private static let deckTool: [String: Any] = [
        "name": "submit_deck",
        "description": "Submit a 40-card Limited deck built from the player's pool.",
        "input_schema": [
            "type": "object",
            "properties": [
                "archetype": [
                    "type": "string",
                    "description": "Colors and plan in a few words, e.g. \"UB control, splash R\".",
                ],
                "main_deck": [
                    "type": "array",
                    "items": deckCardSchema,
                    "description": "Nonbasic cards in the main deck, ordered by mana value.",
                ],
                "basic_lands": [
                    "type": "array",
                    "items": deckCardSchema,
                    "description": "Basic lands by name (Plains, Island, Swamp, Mountain, Forest).",
                ],
                "sideboard": [
                    "type": "array",
                    "items": ["type": "string"],
                    "description": "Notable cards left out, each with when to bring it in (12 words or fewer).",
                ],
                "notes": [
                    "type": "string",
                    "description": "Two or three short lines: how the deck wins and key mulligan or play tips.",
                ],
            ],
            "required": ["archetype", "main_deck", "basic_lands"],
        ],
    ]
}
