import Foundation

/// Minimal Anthropic Messages API client. Replies come back as structured JSON through a strict tool.
struct ClaudeClient {
    let apiKey: String
    let model: String

    private static let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

    private static let pickTool: [String: Any] = [
        "name": "submit_picks",
        "description": "Report the cards in the current booster and every viable pick, best first.",
        "strict": true,
        "input_schema": [
            "type": "object",
            "additionalProperties": false,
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
                    "description": "Every viable pick from the current booster, best first. Leave out clearly worse cards.",
                    "items": [
                        "type": "object",
                        "additionalProperties": false,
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

    private static let deckTool: [String: Any] = [
        "name": "submit_deck",
        "description": "Report the 40-card deck built from the player's pool.",
        "strict": true,
        "input_schema": [
            "type": "object",
            "additionalProperties": false,
            "properties": [
                "cards_from_screen": [
                    "type": "array",
                    "items": ["type": "string"],
                    "description": "Pool cards visible in the screenshot but missing from the listed pool, exact English names, one entry per missing copy. Empty if none.",
                ],
                "colors": [
                    "type": "string",
                    "description": "Deck colors in WUBRG letters, lowercase for a splash, e.g. UB or UBr.",
                ],
                "archetype": [
                    "type": "string",
                    "description": "Short label, e.g. \"UB control\" or \"RW go-wide aggro\".",
                ],
                "main_deck": [
                    "type": "array",
                    "description": "Every non-basic card in the 40, including nonbasic lands from the pool. No basic lands.",
                    "items": [
                        "type": "object",
                        "additionalProperties": false,
                        "properties": [
                            "card": ["type": "string", "description": "Exact English name, as in the pool."],
                            "count": ["type": "integer", "description": "Copies in the 40, at least 1."],
                            "mana_value": ["type": "integer", "description": "Printed mana value (front face). 0 for lands."],
                            "kind": ["type": "string", "enum": ["creature", "noncreature", "land"]],
                        ],
                        "required": ["card", "count", "mana_value", "kind"],
                    ],
                ],
                "basic_lands": [
                    "type": "object",
                    "additionalProperties": false,
                    "properties": [
                        "plains": ["type": "integer"],
                        "island": ["type": "integer"],
                        "swamp": ["type": "integer"],
                        "mountain": ["type": "integer"],
                        "forest": ["type": "integer"],
                    ],
                    "required": ["plains", "island", "swamp", "mountain", "forest"],
                ],
                "sideboard_options": [
                    "type": "array",
                    "description": "Up to 5 pool cards left out that are worth bringing in, and when.",
                    "items": [
                        "type": "object",
                        "additionalProperties": false,
                        "properties": [
                            "card": ["type": "string"],
                            "reason": ["type": "string", "description": "15 words or fewer."],
                        ],
                        "required": ["card", "reason"],
                    ],
                ],
                "plan": [
                    "type": "string",
                    "description": "60 words or fewer: game plan, key cards, and any caveats.",
                ],
            ],
            "required": ["cards_from_screen", "colors", "archetype", "main_deck", "basic_lands", "plan"],
        ],
    ]

    func analyze(
        imageJPEG: Data,
        systemPrompt: String,
        ratingsBlock: String?,
        userText: String
    ) async throws -> PackAnalysis {
        var system: [[String: Any]] = [["type": "text", "text": systemPrompt]]
        if let ratingsBlock {
            system.append(["type": "text", "text": ratingsBlock])
        }
        // Cache the system prompt + ratings so each pick only pays for the screenshot.
        system[system.count - 1]["cache_control"] = ["type": "ephemeral"]

        let content: [[String: Any]] = [
            Self.imageBlock(imageJPEG),
            ["type": "text", "text": userText],
        ]

        let input = try await callTool(
            Self.pickTool, system: system, content: content,
            maxTokens: 16000, timeout: 120, emptyMessage: "Claude's reply didn't include any picks."
        )
        return try JSONDecoder().decode(PackAnalysis.self, from: input)
    }

    /// Not prompt-cached: the pool and its ratings are small enough that it isn't worth it.
    func buildDeck(imageJPEG: Data?, systemPrompt: String, userText: String) async throws -> DeckBuild {
        var content: [[String: Any]] = [["type": "text", "text": userText]]
        if let imageJPEG {
            content.insert(Self.imageBlock(imageJPEG), at: 0)
        }
        let input = try await callTool(
            Self.deckTool,
            system: [["type": "text", "text": systemPrompt]],
            content: content,
            maxTokens: 16000, timeout: 180, emptyMessage: "Claude's reply didn't include a deck."
        )
        return try JSONDecoder().decode(DeckBuild.self, from: input)
    }

    private static func imageBlock(_ jpeg: Data) -> [String: Any] {
        [
            "type": "image",
            "source": [
                "type": "base64",
                "media_type": "image/jpeg",
                "data": jpeg.base64EncodedString(),
            ],
        ]
    }

    /// Sends one user turn and returns the tool's input as JSON data.
    ///
    /// Sonnet 5.5 and Opus 5.5 reject a forced tool_choice, so the tool is offered with
    /// tool_choice auto and strict: true (schema-valid input), and the system prompt tells
    /// Claude to always answer with it. Auto doesn't guarantee a call, so a reply without
    /// one is retried once.
    private func callTool(
        _ tool: [String: Any],
        system: [[String: Any]],
        content: [[String: Any]],
        maxTokens: Int,
        timeout: TimeInterval,
        emptyMessage: String
    ) async throws -> Data {
        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.setValue("application/json", forHTTPHeaderField: "content-type")

        let body: [String: Any] = [
            "model": model,
            "max_tokens": maxTokens,
            "system": system,
            "tools": [tool],
            "tool_choice": ["type": "auto", "disable_parallel_tool_use": true],
            "messages": [["role": "user", "content": content]],
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let toolName = tool["name"] as? String ?? ""
        for attempt in 1...2 {
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            guard status == 200 else {
                throw AppError(Self.errorMessage(status: status, data: data))
            }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw AppError(emptyMessage)
            }

            switch json["stop_reason"] as? String {
            case "max_tokens":
                throw AppError("Claude's reply was cut off. Try again.")
            case "refusal":
                throw AppError("Claude declined this request. Try again, or pick another model in Settings.")
            default:
                break
            }

            let blocks = json["content"] as? [[String: Any]] ?? []
            if let toolUse = blocks.first(where: {
                ($0["type"] as? String) == "tool_use" && ($0["name"] as? String) == toolName
            }), let input = toolUse["input"] {
                return try JSONSerialization.data(withJSONObject: input)
            }
            if attempt == 2 { break }
        }
        throw AppError(emptyMessage)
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
