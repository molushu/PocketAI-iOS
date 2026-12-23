//
//  ChatAPI.swift
//  PocketAI
//
//  Created by zyh on 2026/12/18.
//

import Foundation

struct ChatMessage: Encodable {
    let role: String
    let content: String
    
    init(_ message: Message) {
        switch message.role {
        case .user:
            role = "user"
        case .assistant:
            role = "assistant"
        }
        content = message.text
    }
}

struct ChatRequest: Encodable {
    let messages: [ChatMessage]
}

struct ChatResponse: Decodable {
    let reply: String
}

struct ChatStreamEvent: Decodable {
    let delta: String
    let done: Bool
}

func completedMessages(in history: [Message]) -> [Message] {
    var result: [Message] = []
    var pending: Message?
    
    for item in history {
        switch item.role {
        case .user:
            pending = item
        case .assistant:
            guard let question = pending else { continue }
            pending = nil
            guard item.stopped != true else { continue }
            let clean = item.text.trimmingCharacters(
                in: .whitespacesAndNewlines
            )
            guard !clean.isEmpty else { continue }
            result.append(question)
            result.append(item)
        }
    }
    return result
}

func makeContext(from messages: [Message]) -> [Message] {
    guard let current = messages.last,
          current.role == .user else {
        return []
    }
    let history = Array(messages.dropLast())
    let completed = completedMessages(in: history)
    let rounds = 2
    let recent = completed.suffix(rounds * 2)
    var context = Array(recent)
    context.append(current)
    return context
}

func checkChatJSON() {
    let question = Message(role: .user, text: "去哪儿？")
    let item = ChatMessage(question)
    let request = ChatRequest(messages: [item])
    
    do {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(request)
        print("请求", String(decoding: data, as: UTF8.self))
        let sample = #"{"reply": "去看海吧。"}"#
        let bytes = Data(sample.utf8)
        let response = try JSONDecoder().decode(
            ChatResponse.self, from: bytes
        )
        print("回复", response.reply)
    } catch {
        print("格式检查失败", error)
    }
}
