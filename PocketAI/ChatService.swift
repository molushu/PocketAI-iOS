//
//  ChatService.swift
//  PocketAI
//
//  Created by zyh on 2026/12/19.
//

import Foundation

struct HTTPFailure: Error {
    let code: Int
}

enum AppConfig {
    static func streamURL() throws -> URL {
        let env = ProcessInfo.processInfo.environment
        guard let raw = env["CHAT_ORIGIN"],
              let parts = URLComponents(string: raw),
              parts.scheme?.lowercased() == "https",
              let host = parts.host, !host.isEmpty,
              parts.user == nil, parts.password == nil,
              parts.query == nil, parts.fragment == nil,
              parts.path.isEmpty || parts.path == "/",
              let base = parts.url else {
            throw URLError(.badURL)
        }
        return base.appending(path: "chat/stream")
    }
}

struct ChatService {
    @MainActor
    static func stream(
        to messages: [Message],
        source: ReplySource,
        onDelta: (String) -> Void
    ) async throws {
        #if DEBUG
        switch source {
        case .live:
            break
        case .offline:
            throw URLError(.notConnectedToInternet)
        case .broken, .sample:
            onDelta("周六，")
            try await Task.sleep(for: .seconds(2))
            onDelta("去海边")
            try await Task.sleep(for: .seconds(2))
            if source == .broken {
                throw URLError(.networkConnectionLost)
            }
            onDelta("看日落")
            return
        }
        #endif
        let url = try AppConfig.streamURL()
        var request = URLRequest(url: url)
        request.timeoutInterval = 60
        request.httpMethod = "POST"
        request.setValue(
            "application/json",
            forHTTPHeaderField: "Content-Type"
        )

        let items = messages.map { item in
            ChatMessage(item)
        }
        let body = ChatRequest(messages: items)
        request.httpBody = try JSONEncoder().encode(body)

        let (bytes, metadata) = try await
            URLSession.shared.bytes(for: request)
        let transfer = bytes.task
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            guard let http = metadata as? HTTPURLResponse else {
                throw URLError(.badServerResponse)
            }
            guard (200...299).contains(http.statusCode) else {
                throw HTTPFailure(code: http.statusCode)
            }
            let decoder = JSONDecoder()
            for try await line in bytes.lines {
                try Task.checkCancellation()
                let event = try decoder.decode(
                    ChatStreamEvent.self, from: Data(line.utf8)
                )
                if !event.delta.isEmpty {
                    onDelta(event.delta)
                }
                if event.done { return }
            }
            throw URLError(.networkConnectionLost)
        } onCancel: {
            transfer.cancel()
        }
    }
    
    static func hint(for error: Error) -> String {
        if let http = error as? HTTPFailure {
            switch http.code {
            case 429:
                return "请求过多，请稍后再试"
            case 500...599:
                return "服务暂时不可用，请稍后再试"
            default:
                return "请求失败（HTTP \(http.code)）"
            }
        }
        
        if let network = error as? URLError {
            switch network.code {
            case .badURL:
                return "请检查CHAT_ORIGIN的HTTPS地址"
            case .networkConnectionLost:
                return "回复中断，请重试"
            case .notConnectedToInternet:
                return "网络不可用，请检查网络连接"
            case .timedOut:
                return "请求超时，请稍后再试"
            case .cannotConnectToHost:
                return "无法连接服务，请确认服务已启动"
            default:
                return "连接异常，请稍后再试"
            }
        }
        
        if error is DecodingError {
            return "回复格式有误，请稍后再试"
        }
        return "发送失败，请稍后再试"
    }
}
