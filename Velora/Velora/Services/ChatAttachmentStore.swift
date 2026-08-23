//
//  ChatAttachmentStore.swift
//  VELORA
//
//  Local disk cache for chat image attachments (pending uploads + downloads).
//

import Foundation
import UIKit

enum ChatAttachmentStore {
    private static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Velora/chat-attachments", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    static func save(_ data: Data, attachmentId: UUID) {
        let url = directory.appendingPathComponent("\(attachmentId.uuidString.lowercased()).jpg")
        try? data.write(to: url, options: .atomic)
    }

    static func load(_ attachmentId: UUID) -> Data? {
        let url = directory.appendingPathComponent("\(attachmentId.uuidString.lowercased()).jpg")
        return try? Data(contentsOf: url)
    }

    static func loadImage(_ attachmentId: UUID) -> UIImage? {
        guard let data = load(attachmentId) else { return nil }
        return UIImage(data: data)
    }

    static func remove(_ attachmentId: UUID) {
        let url = directory.appendingPathComponent("\(attachmentId.uuidString.lowercased()).jpg")
        try? FileManager.default.removeItem(at: url)
    }
}
