//
//  ConversationStorage.swift
//  PocketAI
//
//  Created by zyh on 2026/12/17.
//

import Foundation

enum ConversationStorage {
    private static var file: URL {
        URL.documentsDirectory
            .appending(path: "conversations.json")
    }
    
    static func save(_ chats: [Conversation]) throws {
        let data = try JSONEncoder().encode(chats)
        try data.write(to: file, options: .atomic)
    }
    
    static func load() throws -> [Conversation] {
        let data = try Data(contentsOf: file)
        return try JSONDecoder().decode(
            [Conversation].self, from: data)
    }
}
