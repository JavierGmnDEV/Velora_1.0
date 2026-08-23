//
//  ChatPhotoSendPreviewSheet.swift
//  VELORA
//
//  WhatsApp-style preview before sending a chat photo.
//

import SwiftUI

struct ChatPhotoSendPreviewSheet: View {
    let image: UIImage
    var onSend: () -> Void
    var onSendViewOnce: () -> Void
    var onChooseAnother: () -> Void
    var onCancel: () -> Void

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .padding(.horizontal, 8)
                .padding(.top, 56)
                .padding(.bottom, 120)

            VStack {
                HStack {
                    Button(action: onCancel) {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Color.white.opacity(0.15)))
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)

                Spacer()

                bottomBar
            }
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 14) {
            Text(T("Choose how to send this photo.", "Elige cómo enviar esta foto."))
                .font(Velora.label(13, .regular))
                .foregroundStyle(Velora.textSecondary)
                .multilineTextAlignment(.center)

            HStack(spacing: 12) {
                Button(action: onChooseAnother) {
                    Label(T("Another photo", "Otra foto"), systemImage: "photo.on.rectangle.angled")
                        .font(Velora.label(13, .semibold))
                        .foregroundStyle(Velora.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.white.opacity(0.08))
                        }
                }
                .buttonStyle(.plain)

                Button(action: onSendViewOnce) {
                    Label(T("View once", "Ver una sola vez"), systemImage: "eye.fill")
                        .font(Velora.label(13, .semibold))
                        .foregroundStyle(Velora.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.white.opacity(0.08))
                        }
                }
                .buttonStyle(.plain)
            }

            Button(action: onSend) {
                HStack(spacing: 8) {
                    Text(T("Send photo", "Enviar foto"))
                        .font(Velora.label(16, .semibold))
                    Image(systemName: "arrow.up")
                        .font(.system(size: 14, weight: .bold))
                }
                .foregroundStyle(Velora.inkDeep)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Velora.goldSheen)
                }
            }
            .buttonStyle(PressableStyle())
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        .padding(.bottom, 24)
        .background {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea(edges: .bottom)
        }
    }
}
