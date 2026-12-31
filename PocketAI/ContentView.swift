//
//  ContentView.swift
//  PocketAI
//
//  Created by zyh on 2026/12/14.
//

import SwiftUI
import Combine
import UIKit
import PhotosUI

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

private struct MediaRoute: Identifiable {
    let id: String

    var record: MediaRecord? {
        MediaRecord.samples.first { $0.id == id }
    }
}

private struct ChatMediaCards: View {
    @State private var route: MediaRoute?
    private let ids = ["P01", "V02"]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("样例 · 海边的搜索结果").font(.headline)
            ForEach(ids, id: \.self) { id in
                Button {
                    route = MediaRoute(id: id)
                } label: {
                    HStack {
                        Image(id)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 84, height: 56)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        VStack(alignment: .leading) {
                            Text("海边")
                            Text(id).font(.caption.monospaced())
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding()
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
        .sheet(item: $route) { selected in
            NavigationStack {
                Group {
                    if let item = selected.record {
                        ScrollView {
                            VStack(spacing: 16) {
                                Image(item.id)
                                    .resizable()
                                    .scaledToFit()
                                Text(item.name).font(.title2)
                                Text(item.id).monospaced()
                                Text(item.kind == .photo ? "样例原图" : "视频封面")
                                Text(item.capturedAt, style: .date)
                            }
                        }
                    } else {
                        ContentUnavailableView("素材已失效", systemImage: "photo")
                    }
                }
                .navigationTitle("媒体详情")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    Button("关闭") { route = nil }
                }
            }
        }
    }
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
                        ChatMediaCards()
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
    let capturedAt: Date
    let thumbnail: String

    static let samples: [MediaRecord] = {
        let calendar = Calendar.current
        func time(_ day: Int, _ hour: Int) -> Date {
            let parts = DateComponents(year: 2026, month: 6, day: day, hour: hour)
            return calendar.date(from: parts)!
        }
        return [
            .init(id: "P01", name: "海边", kind: .photo,
                  capturedAt: time(8, 9), thumbnail: "water.waves"),
            .init(id: "V02", name: "海边", kind: .video,
                  capturedAt: time(9, 12), thumbnail: "sun.horizon.fill"),
            .init(id: "P03", name: "灯塔", kind: .photo,
                  capturedAt: time(9, 18), thumbnail: "light.beacon.max.fill"),
            .init(id: "P04", name: "帆船", kind: .photo,
                  capturedAt: time(8, 16), thumbnail: "sailboat.fill"),
            .init(id: "P05", name: "云朵", kind: .photo,
                  capturedAt: time(9, 18), thumbnail: "cloud.fill")
        ]
    }()
}

private struct AlbumDay: Identifiable {
    let id: Date
    let records: [MediaRecord]

    static func group(_ items: [MediaRecord], calendar: Calendar = .current) -> [AlbumDay] {
        let buckets = Dictionary(grouping: items) { item in
            calendar.startOfDay(for: item.capturedAt)
        }
        return buckets.keys.sorted(by: >).map { day in
            let ordered = (buckets[day] ?? []).sorted { a, b in
                if a.capturedAt == b.capturedAt {
                    return a.id < b.id
                }
                return a.capturedAt > b.capturedAt
            }
            return AlbumDay(id: day, records: ordered)
        }
    }
}

private struct PhotoPreview: View {
    @State private var selection: PhotosPickerItem?
    @State private var preview: UIImage?
    @State private var loading = false
    @State private var problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            PhotosPicker(selection: $selection, matching: .images) {
                Label("选择一张照片", systemImage: "photo")
            }
            .disabled(loading)
            if loading { ProgressView("正在读取…") }
            if let problem {
                Text(problem).foregroundStyle(.red)
            }
            if let preview {
                Image(uiImage: preview)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: 220)
                Button("清除预览") { self.preview = nil }
                    .disabled(loading)
            }
        }
        .task(id: selection) {
            guard let selection else { return }
            await load(selection)
        }
    }

    @MainActor
    private func load(_ item: PhotosPickerItem) async {
        loading = true
        problem = nil
        defer {
            loading = false
            selection = nil
        }
        do {
            let data = try await item.loadTransferable(type: Data.self)
            try Task.checkCancellation()
            guard let data else {
                problem = "未取得照片数据，请重新选择。"
                return
            }
            guard let image = UIImage(data: data) else {
                problem = "无法解码，请换一张照片。"
                return
            }
            preview = image
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            problem = "读取失败，请稍后重试。"
        }
    }
}

private struct AlbumView: View {
    @State private var items = MediaRecord.samples
    private let columns = Array(repeating: GridItem(.flexible()), count: 2)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    PhotoPreview()
                    ForEach(AlbumDay.group(items)) { day in
                        Text(day.id, format: .dateTime.year().month().day())
                            .font(.headline)
                        LazyVGrid(columns: columns, spacing: 14) {
                            ForEach(day.records) { item in
                                tile(item)
                            }
                        }
                    }
                }
                .padding()
            }
            .navigationTitle("相册")
            .toolbar {
                Button("刷新") {
                    items.reverse()
                }
            }
        }
    }
    
    private func tile(_ item: MediaRecord) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            RoundedRectangle(cornerRadius: 14)
                .fill(item.kind == .video ? Color.indigo.gradient : Color.teal.gradient)
                .aspectRatio(1.4, contentMode: .fit)
                .overlay {
                    Image(systemName: item.thumbnail)
                        .font(.largeTitle)
                        .foregroundStyle(.white)
                }
                .accessibilityHidden(true)
            Label(item.kind.title, systemImage: item.kind.symbol)
                .font(.caption)
            Text(item.name)
            HStack {
                Text(item.id)
                Text(item.capturedAt, style: .time)
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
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
