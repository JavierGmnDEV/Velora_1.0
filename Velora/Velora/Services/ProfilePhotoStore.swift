//
//  ProfilePhotoStore.swift
//  VELORA
//
//  Local disk storage for user-picked profile photos (Documents/ProfilePhotos).
//

import UIKit

enum ProfilePhotoStore {
    private static var directory: URL {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("ProfilePhotos", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    static func fileURL(for id: String) -> URL {
        directory.appendingPathComponent("\(id).jpg")
    }

    /// Saves a JPEG and returns a stable photo id for `Profile.photoNames`.
    @discardableResult
    static func save(_ image: UIImage, id: String = UUID().uuidString, quality: CGFloat = 0.82) -> String? {
        let normalized = image.normalizedOrientation()
        guard let data = normalized.jpegData(compressionQuality: quality) else { return nil }
        do {
            try data.write(to: fileURL(for: id), options: .atomic)
            return id
        } catch {
            return nil
        }
    }

    static func load(_ id: String) -> UIImage? {
        if let asset = UIImage(named: id) { return asset }
        let url = fileURL(for: id)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return UIImage(data: data)
    }

    static func delete(_ id: String) {
        try? FileManager.default.removeItem(at: fileURL(for: id))
    }
}

extension UIImage {
    /// Fixes orientation so Vision and JPEG export see upright pixels.
    func normalizedOrientation() -> UIImage {
        guard imageOrientation != .up else { return self }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = scale
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
