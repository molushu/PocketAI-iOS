//
//  ChatModels.swift
//  PocketAI
//
//  Created by zyh on 2026/12/14.
//

import Foundation

enum ReplySource: String, CaseIterable {
    case live = "真实服务"
    #if DEBUG
    case offline = "断网"
    case broken = "中断"
    case sample = "正常样本"
    #endif
}

enum Role: Codable {
    case user
    case assistant
}

struct Message: Identifiable, Codable {
    private(set) var id = UUID()
    let role: Role
    var text: String
    var stopped: Bool? = nil
}

struct Conversation: Identifiable, Codable {
    private(set) var id = UUID()
    var title: String
    var messages: [Message]
    var updatedAt = Date()
    var source: ReplySource = .live
    var draft = ""
    var isSending = false
    var replyStartedAt: Date? = nil
    var sendError: String? = nil
    var failedQuestionID: UUID? = nil
    var replyTask: Task<Void, Never>? = nil
    var partial: Message? = nil
    var visibleMessages: [Message] {
        guard let partial else {return messages}
        return messages + [partial]
    }
    
    enum CodingKeys: String, CodingKey {
        case id, title, messages, updatedAt
    }
}
