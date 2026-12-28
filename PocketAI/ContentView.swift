//
//  ContentView.swift
//  PocketAI
//
//  Created by zyh on 2026/12/14.
//

import SwiftUI
import Combine
import UIKit

struct SelectableReply: UIViewRepresentable {
    let text: String
    
    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.isEditable = false
        view.isSelectable = true
        view.font = .preferredFont(forTextStyle: .body)
        view.adjustsFontForContentSizeCategory = true
        view.textContainer.widthTracksTextView = true
        view.isScrollEnabled = true
        view.backgroundColor = .clear
        return view
    }
    
    func updateUIView(_ view: UITextView, context: Context) {
        guard view.text != text else { return }
        view.text = text
    }
}

struct ReplyProgress: View {
    let start: Date
    @State private var now = Date()
    
    private let timer = Timer.publish(
        every: 0.25, on: .main, in: .common
    ).autoconnect()
    
    private var seconds: Int {
        max(0, Int(now.timeIntervalSince(start)))
    }
    
    var body: some View {
        ProgressView("正在回复...\(seconds)秒")
            .monospacedDigit()
            .onReceive(timer) { date in
                print("tick", date.timeIntervalSince(start))
                now = date
            }
    }
}

private struct ReadingTarget: Identifiable {
    let id: UUID
}

struct ChatView: View {
    @State private var target: ReadingTarget?
    @Binding var chat: Conversation
    @State private var isChatVisible = false
    let onSend: () -> Void
    let onRetry: () -> Void
    
    var body: some View {
        VStack(spacing: 0) {
            #if DEBUG
            Picker("回复来源", selection: $chat.source) {
                ForEach(ReplySource.allCases, id: \.self) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .disabled(chat.isSending)
            #endif
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(chat.visibleMessages) { message in
                            MessageBubble(message: message) { id in
                                target = ReadingTarget(id: id)
                            }
                        }
                        Color.clear
                            .frame(height: 1)
                            .id("chatEnd")
                    }
                    .padding(16)
                }
                .onChange(of: chat.visibleMessages.count) {
                    withAnimation(.easeOut(duration: 0.35)) {
                        proxy.scrollTo("chatEnd", anchor: .bottom)
                    }
                }
            }
            Divider()
            if chat.isSending {
                HStack {
                    if isChatVisible, let start = chat.replyStartedAt {
                        ReplyProgress(start: start)
                    }
                    Button("停止") {
                        chat.replyTask?.cancel()
                    }
                }
                .padding(.top, 8)
            }
            if let hint = chat.sendError {
                Text(hint)
                    .foregroundStyle(.red)
                    .padding(.top, 8)
                if chat.failedQuestionID != nil {
                    Button("重试") {
                        onRetry()
                    }
                }
            }
            ComposerView(
                draft: $chat.draft,
                isSending: chat.isSending
            ) {
                onSend()
            }
        }
        .navigationTitle(chat.title)
        .sheet(item: $target) { selected in
            NavigationStack {
                Group {
                    if let reply = chat.visibleMessages.first(where: {
                        $0.id == selected.id
                    }) {
                        VStack(alignment: .leading, spacing: 12) {
                            #if DEBUG
                            Text(reply.id.uuidString)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            #endif
                            SelectableReply(text: reply.text)
                                .id(reply.id)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                    } else {
                        ContentUnavailableView("找不到这条回复", systemImage: "text.bubble")
                    }
                }
                .navigationTitle("阅读回复")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    Button("关闭") {
                        target = nil
                    }
                }
            }
        }
        .onAppear { isChatVisible = true }
        .onDisappear { isChatVisible = false }
    }
}

struct ContentView: View {
    @State private var store = ChatStore()
    
    var body: some View {
        ConversationListView(store: store)
            .onAppear {
                checkChatJSON()
            }
    }
}
