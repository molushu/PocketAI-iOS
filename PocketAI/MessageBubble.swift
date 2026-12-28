//
//  MessageBubble.swift
//  PocketAI
//
//  Created by zyh on 2026/12/14.
//

import SwiftUI
import UIKit

struct MessageBubble: View {
    let message: Message
    let onRead: (UUID) -> Void
    
    var isUser: Bool {
        message.role == .user
    }
    
    var body: some View {
        HStack {
            if isUser {
                Spacer(minLength: 40)
            }

            VStack(alignment: .leading, spacing: 4) {
                if !message.text.isEmpty {
                    Text(message.text)
                        .font(.body)
                        .lineLimit(nil)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if message.stopped == true {
                    Text("已停止")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .foregroundStyle(isUser ? Color.white : Color.primary)
                .background(isUser ? Color.indigo : Color.gray.opacity(0.16))
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .contextMenu {
                    if message.role == .assistant, !message.text.isEmpty {
                        Button("阅读回复") {
                            onRead(message.id)
                        }
                        Button("复制回复") {
                            UIPasteboard.general.string = message.text
                        }
                    }
                }

            if !isUser {
                Spacer(minLength: 40)
            }
        }
    }
}
