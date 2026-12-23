//
//  ConversationListView.swift
//  PocketAI
//
//  Created by zyh on 2026/12/16.
//

import SwiftUI

struct ConversationListView: View {
    @Bindable var store: ChatStore
    @State private var path: [UUID] = []
    @State private var showsDelete = false
    @State private var deleteFailed = false
    
    private func binding(for chat: Conversation) -> Binding<Conversation> {
        Binding(
            get: {
                store.chats.first { $0.id == chat.id } ?? chat
            },
            set: { value in
                if let i = store.chats.firstIndex(
                    where: { $0.id == chat.id }
                ) {
                    store.chats[i] = value
                }
            }
        )
    }
    
    var body: some View {
        NavigationStack(path: $path) {
            List(store.sortedChats) { chat in
                NavigationLink(value: chat.id) {
                    Text(chat.title)
                }
            }
            .navigationTitle("会话")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("新对话") {
                        let id = store.createConversation()
                        path = [id]
                    }
                }
            }
            .navigationDestination(for: UUID.self) { id in
                if let index = store.chats.firstIndex(
                    where: {$0.id == id}
                ) {
                    let chat = store.chats[index]
                    ChatView(chat: binding(for: chat)) {
                        store.send(at: index)
                    } onRetry: {
                        store.retry(at: index)
                    }
                    .toolbar {
                        Button("删除") {
                            showsDelete = true
                        }
                        .disabled(!store.canDelete)
                    }
                    .alert("删除[\(chat.title)]？",
                           isPresented: $showsDelete) {
                        Button("取消", role: .cancel) {}
                        Button("删除会话", role: .destructive) {
                            if store.deleteConversation(id: id) {
                                path = []
                            } else {
                                deleteFailed = true
                            }
                        }
                    } message: {
                        Text("这段会话的所有消息也会删除。")
                    }
                    .alert("删除失败，请重试", isPresented: $deleteFailed) {
                        Button("好", role: .cancel) {}
                    }
                } else {
                    Text("找不到会话")
                }
            }
        }
    }
}
