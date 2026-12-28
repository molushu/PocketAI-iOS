//
//  ComposerView.swift
//  PocketAI
//
//  Created by zyh on 2026/12/15.
//

import SwiftUI

struct ComposerView: View {
    @Binding var draft: String
    let isSending: Bool
    let onSend: () -> Void
    
    private var isDraftBlank: Bool {
        draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    
    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("输入消息", text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .textFieldStyle(.roundedBorder)
            
//            Button("发送") {
//                onSend()
//            }
            Button {
                onSend()
            } label: {
                Text("发送")
                    .padding(12)
                    .contentShape(Rectangle())
            }
            .disabled(isSending || isDraftBlank)
        }
        .padding(12)
    }
}
