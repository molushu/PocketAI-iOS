//
//  ChatStore.swift
//  PocketAI
//
//  Created by zyh on 2026/12/15.
//

import Foundation
import Observation

@MainActor
@Observable
final class ChatStore {
    var draft = ""
    private(set) var isSending = false
    
    var chats = [
        Conversation(
            title: "周末出游",
            messages: [
                Message(role: .user, text: "去哪儿？"),
                Message(role: .assistant, text: "去看海吧。"),
                Message(role: .user, text: "想看日出，怎么安排？"),
                Message(role: .assistant, text: "我们前一晚住在海边。早上沿着木栈道走到灯塔，等太阳升起来，再回小镇吃一碗热腾腾的面。"),
                Message(role: .user, text: "要带什么？"),
                Message(role: .assistant, text: "带一件薄外套和一壶热茶。海边风大，拍照前记得把帽子收进背包，免得被风吹走。还可以准备一本小小的速写本，记下清晨的天色。背包侧边放一把折叠伞，最里面留个位置，回来的时候正好装下路上买的纪念品。"),
                Message(role: .user, text: "吃完早饭去哪儿？"),
                Message(role: .assistant, text: "沿着老街往南走，到蓝色邮局挑两张明信片。一张寄给朋友，另一张留给自己。邮局旁边有一家旧书店，门前摆着一张木头长椅。要是时间还早，就在那儿坐一会儿，翻一翻本地的老地图，找找我们早上走过的路。"),
                Message(role: .user, text: "如果下雨呢？"),
                Message(role: .assistant, text: "那就去车站对面的海洋馆。先看水母，再去二楼听讲解，出门时顺便看看雨停了没有。如果还在下雨，就沿着连廊走到尽头，那里有一家能看见港口的咖啡馆。坐在窗边喝杯热可可，等雨停了，再去码头拍一张合影。"),
                Message(role: .user, text: "回程在哪儿集合？"),
                Message(role: .assistant, text: "下午四点，在灯塔下见。")
            ],
            updatedAt: Date().addingTimeInterval(-3600)
        ),
        Conversation(
            title: "晚餐",
            messages: [
                Message(role: .user, text: "吃什么？"),
                Message(role: .assistant, text: "番茄面。")
            ],
            updatedAt: Date().addingTimeInterval(-7200)
        )
    ]
    
    private var canSave = true
    
    init() {
        do {
            chats = try ConversationStorage.load()
        } catch CocoaError.fileReadNoSuchFile {
            // 首次启动，保留样例
        } catch {
            canSave = false
            print("读取失败，已暂停保存", error)
        }
    }
    
    private func save() {
        guard canSave else { return }
        do {
            try ConversationStorage.save(chats)
        } catch {
            print("保存失败", error)
        }
    }
    
    var sortedChats: [Conversation] {
        chats.sorted { $0.updatedAt > $1.updatedAt }
    }
    
    func createConversation() -> UUID {
        let chat = Conversation(
            title: "新对话",
            messages: []
        )
        chats.append(chat)
        save()
        return chat.id
    }
    
    var canDelete: Bool {
        canSave
    }
    
    func deleteConversation(id: UUID) -> Bool {
        guard canDelete else { return false }
        let remaining = chats.filter { $0.id != id }
        guard remaining.count < chats.count else {
            return false
        }
        do {
            try ConversationStorage.save(remaining)
            chats.first {$0.id == id}?.replyTask?.cancel()
            chats = remaining
            return true
        } catch {
            print("删除失败", error)
            return false
        }
    }
    
    private func makeTitle(from text: String) -> String {
        let line = text
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        return String(line.prefix(8))
    }
    
    func send(at index: Int) {
        guard chats.indices.contains(index) else { return }
        guard !chats[index].isSending else { return }
        let text = chats[index].draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let message = Message(role: .user, text: text)
        if chats[index].messages.isEmpty {
            chats[index].title = makeTitle(from: text)
        }
        chats[index].messages.append(message)
        chats[index].updatedAt = Date()
        chats[index].draft = ""
        save()
        
        startReply(at: index, questionID: message.id)
    }
    
    func retry(at index: Int) {
        guard chats.indices.contains(index) else {return}
        guard !chats[index].isSending else {return}
        guard let id = chats[index].failedQuestionID,
              let last = chats[index].messages.last,
              last.role == .user,
              last.id == id else {return}
        
        startReply(at: index, questionID: id)
    }
    
    private func startReply(at index: Int, questionID: UUID) {
        let conversationID = chats[index].id
        let source = chats[index].source
        let snapshot = makeContext(from: chats[index].messages)
        chats[index].sendError = nil
        chats[index].failedQuestionID = nil
        chats[index].replyStartedAt = Date()
        chats[index].isSending = true

        chats[index].replyTask = Task {
            defer {
                if let current = chats.firstIndex(
                    where: { $0.id == conversationID }
                ) {
                    chats[current].partial = nil
                    chats[current].replyTask = nil
                    chats[current].replyStartedAt = nil
                    chats[current].isSending = false
                }
            }

            var answer = Message(role: .assistant, text: "")
            do {
                try await ChatService.stream(
                    to: snapshot,
                    source: source
                ) { delta in
                    guard !Task.isCancelled else { return }
                    guard let i = chats.firstIndex(
                        where: { $0.id == conversationID }
                    ) else { return }
                    answer.text += delta
                    chats[i].partial = answer
                }
                try Task.checkCancellation()
                guard !answer.text.isEmpty else {
                    throw URLError(.badServerResponse)
                }
            } catch {
                guard Task.isCancelled else {
                    if let i = chats.firstIndex(
                        where: { $0.id == conversationID }
                    ) {
                        chats[i].failedQuestionID = questionID
                        chats[i].sendError = ChatService.hint(for: error)
                    }
                    return
                }
                answer.stopped = true
            }

            guard let current = chats.firstIndex(
                where: { $0.id == conversationID }
            ) else { return }
            chats[current].partial = nil
            chats[current].messages.append(answer)
            chats[current].updatedAt = Date()
            save()
        }
    }
}
