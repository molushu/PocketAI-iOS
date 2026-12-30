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
    @State private var expandedIDs: Set<UUID> = []
    @State private var assistantOnly = false
    private func toggleExpansion(_ id: UUID) {
        if expandedIDs.contains(id) {
            expandedIDs.remove(id)
        } else {
            expandedIDs.insert(id)
        }
    }
    #if DEBUG
    @State private var history: [Message] = []
    #endif

    private var allRows: [Message] {
        #if DEBUG
        history + chat.visibleMessages
        #else
        chat.visibleMessages
        #endif
    }
    private var rows: [Message] {
        guard assistantOnly else {
            return allRows
        }
        return allRows.filter { $0.role == .assistant }
    }
    
    let onSend: () -> Void
    let onRetry: () -> Void
    
    var body: some View {
        VStack(spacing: 0) {
            #if DEBUG
            Button(history.isEmpty ? "在开头插入历史" : "移除模拟历史") {
                if history.isEmpty {
                    history = [Message(role: .user, text: "上次说好周末出发。")]
                } else {
                    history.removeAll()
                }
            }
            .disabled(chat.isSending)
            Picker("回复来源", selection: $chat.source) {
                ForEach(ReplySource.allCases, id: \.self) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .disabled(chat.isSending)
            #endif
            Toggle("只看助手回复", isOn: $assistantOnly)
                .padding(.horizontal)
                .padding(.vertical, 8)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(rows, id: \.id) { message in
                            MessageBubble(
                                message: message,
                                isExpanded: expandedIDs.contains(message.id),
                                onToggle: { toggleExpansion(message.id) },
                                onRead: { id in
                                    target = ReadingTarget(id: id)
                                }
                            )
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

private enum MediaKind {
    case photo
    case video

    var title: String {
        switch self {
        case .photo: return "照片"
        case .video: return "视频"
        }
    }

    var symbol: String {
        switch self {
        case .photo: return "photo"
        case .video: return "video"
        }
    }
}

private struct MediaRecord: Identifiable {
    let id: String
    let name: String
    let kind: MediaKind

    static let samples: [MediaRecord] = [
        .init(id: "P01", name: "海边", kind: .photo),
        .init(id: "V02", name: "海边", kind: .video),
        .init(id: "P03", name: "灯塔", kind: .photo)
    ]
}

private struct AlbumView: View {
    @State private var items = MediaRecord.samples

    var body: some View {
        NavigationStack {
            List(items) { item in
                HStack {
                    VStack(alignment: .leading) {
                        Text(item.name)
                        Text(item.id)
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Label(item.kind.title, systemImage: item.kind.symbol)
                }
            }
            .navigationTitle("相册")
            .toolbar {
                Button("刷新") {
                    items = Array(items.reversed())
                }
            }
        }
    }
}

private enum MainTab: Hashable {
    case chat, album, records, profile
}

struct ContentView: View {
    @State private var store = ChatStore()
    @State private var selection: MainTab = .chat
    
    var body: some View {
        TabView(selection: $selection) {
            ConversationListView(store: store)
                .tabItem { Label("聊天", systemImage: "bubble.left") }
                .tag(MainTab.chat)

            AlbumView()
                .tabItem { Label("相册", systemImage: "photo") }
                .tag(MainTab.album)

            ContentUnavailableView("暂无记录", systemImage: "clock")
                .tabItem { Label("记录", systemImage: "clock") }
                .tag(MainTab.records)

            ContentUnavailableView("暂无个人信息", systemImage: "person")
                .tabItem { Label("我的", systemImage: "person") }
                .tag(MainTab.profile)
        }
        .onAppear {
            checkChatJSON()
        }
    }
}
