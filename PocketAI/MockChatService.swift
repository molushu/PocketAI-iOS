//
//  MockChatService.swift
//  PocketAI
//
//  Created by zyh on 2026/12/16.
//

import Foundation

struct MockChatService {
    static func reply(to text: String) async throws -> String {
        try await Task.sleep(for: .seconds(2))
        return "收到：\(text)"
    }
}
