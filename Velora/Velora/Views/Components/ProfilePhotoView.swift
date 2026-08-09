//
//  ProfilePhotoView.swift
//  VELORA
//
//  Photo surface used by cards, chat rows and the full profile. When a photo is
//  missing it degrades to an elegant monogram rather than a broken image.
//

import SwiftUI
import UIKit

struct ProfilePhotoView: View {
    let profile: Profile
    var photoIndex: Int = 0
    var cornerRadius: CGFloat = 28

    private var remoteURL: URL? {
        guard profile.remotePhotoURLs.indices.contains(photoIndex) else { return nil }
        return URL(string: profile.remotePhotoURLs[photoIndex])
    }

    private var resolvedImage: UIImage? {
        guard profile.photoNames.indices.contains(photoIndex) else { return nil }
        return ProfilePhotoStore.load(profile.photoNames[photoIndex])
    }

    var body: some View {
        // A Color anchors the layout; the image lives in an overlay so it
        // can never widen the frame it sits in.
        Color(Velora.surfaceRaised)
            .overlay {
                if let remoteURL {
                    AsyncImage(url: remoteURL) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        case .failure:
                            monogram
                        case .empty:
                            ProgressView().tint(Velora.gold)
                        @unknown default:
                            monogram
                        }
                    }
                    .allowsHitTesting(false)
                } else if let resolvedImage {
                    Image(uiImage: resolvedImage)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .allowsHitTesting(false)
                } else {
                    monogram
                }
            }
            .clipShape(.rect(cornerRadius: cornerRadius, style: .continuous))
    }

    private var monogram: some View {
        ZStack {
            LinearGradient(
                colors: [Velora.surfaceRaised, Velora.ember.opacity(0.35), Velora.inkDeep],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            Text(String(profile.displayName.prefix(1)).uppercased())
                .font(Velora.display(72, .light))
                .foregroundStyle(Velora.gold.opacity(0.7))
        }
        .allowsHitTesting(false)
    }
}

struct AvatarView: View {
    let profile: Profile
    var size: CGFloat = 56

    var body: some View {
        ProfilePhotoView(profile: profile, cornerRadius: size / 2)
            .frame(width: size, height: size)
    }
}

/// Rounded-square avatar with optional WhatsApp-style status ring (for Matches).
struct SquareAvatarView: View {
    let profile: Profile
    var size: CGFloat = 72
    var showStatusRing: Bool = true
    var ringSeen: Bool = false

    private var corner: CGFloat { size * 0.22 }

    var body: some View {
        ProfilePhotoView(profile: profile, cornerRadius: corner * 0.85)
            .frame(width: size - (showStatusRing ? 8 : 0), height: size - (showStatusRing ? 8 : 0))
            .clipShape(.rect(cornerRadius: corner * 0.85, style: .continuous))
            .padding(showStatusRing ? 4 : 0)
            .background {
                if showStatusRing {
                    RoundedRectangle(cornerRadius: corner, style: .continuous)
                        .strokeBorder(
                            AngularGradient(
                                colors: ringSeen
                                    ? [Color.white.opacity(0.25), Color.white.opacity(0.12)]
                                    : [Velora.gold, Velora.ember, Velora.goldSoft, Velora.gold],
                                center: .center
                            ),
                            lineWidth: 2.5
                        )
                }
            }
            .frame(width: size, height: size)
    }
}

/// Small gold-outlined badge for verification state.
struct VerifiedBadge: View {
    let state: VerificationState

    var body: some View {
        if state.isVerified {
            HStack(spacing: 4) {
                Image(systemName: state == .idVerified ? "checkmark.seal.fill" : "checkmark.circle.fill")
                    .font(.system(size: 11, weight: .bold))
                Text(state.localizedName)
                    .font(Velora.label(11, .semibold))
            }
            .foregroundStyle(Velora.inkDeep)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(Velora.goldSheen))
        }
    }
}

struct ZodiacBadge: View {
    let sign: ZodiacSign
    var compact: Bool = false

    var body: some View {
        HStack(spacing: 6) {
            Text(sign.glyph)
                .font(.system(size: compact ? 13 : 15))
            if !compact {
                Text(sign.localizedName)
                    .font(Velora.label(13, .medium))
            }
            Image(systemName: sign.element.symbolName)
                .font(.system(size: 9, weight: .semibold))
                .opacity(0.7)
        }
        .foregroundStyle(Velora.goldSoft)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background {
            Capsule()
                .fill(Velora.gold.opacity(0.12))
                .overlay { Capsule().strokeBorder(Velora.gold.opacity(0.35), lineWidth: 1) }
        }
    }
}

/// Reusable empty state.
struct EmptyStateView: View {
    let symbol: String
    let title: String
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 34, weight: .thin))
                .foregroundStyle(Velora.gold.opacity(0.7))
            Text(title)
                .font(Velora.display(22))
                .foregroundStyle(Velora.textPrimary)
                .multilineTextAlignment(.center)
            Text(message)
                .font(Velora.label(14, .regular))
                .foregroundStyle(Velora.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(GoldButtonStyle(filled: false))
                    .padding(.top, 6)
                    .frame(maxWidth: 260)
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity)
    }
}


