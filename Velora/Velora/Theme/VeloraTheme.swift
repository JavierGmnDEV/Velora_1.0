//
//  VeloraTheme.swift
//  VELORA
//
//  Central design system: "Velvet Midnight" — deep ink surfaces, champagne gold
//  and rose-ember accents, editorial serif display type.
//

import SwiftUI

/// Brand palette. All colors are literal so the app reads identically in light
/// and dark appearance (VELORA ships a single, intentional velvet aesthetic).
enum Velora {
    // MARK: Colors
    static let ink = Color(red: 0.043, green: 0.039, blue: 0.063)
    static let inkDeep = Color(red: 0.020, green: 0.018, blue: 0.035)
    static let surface = Color(red: 0.082, green: 0.071, blue: 0.110)
    static let surfaceRaised = Color(red: 0.118, green: 0.098, blue: 0.153)
    static let hairline = Color(red: 0.259, green: 0.227, blue: 0.318)

    static let gold = Color(red: 0.851, green: 0.702, blue: 0.424)
    static let goldSoft = Color(red: 0.937, green: 0.859, blue: 0.694)
    static let ember = Color(red: 0.761, green: 0.357, blue: 0.431)
    static let jade = Color(red: 0.443, green: 0.694, blue: 0.588)

    static let textPrimary = Color(red: 0.961, green: 0.945, blue: 0.918)
    static let textSecondary = Color(red: 0.663, green: 0.639, blue: 0.706)
    static let textMuted = Color(red: 0.455, green: 0.435, blue: 0.502)

    // MARK: Gradients
    static var backdrop: LinearGradient {
        LinearGradient(
            colors: [inkDeep, ink, Color(red: 0.078, green: 0.055, blue: 0.098)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    static var goldSheen: LinearGradient {
        LinearGradient(
            colors: [goldSoft, gold, Color(red: 0.694, green: 0.541, blue: 0.302)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    static var emberSheen: LinearGradient {
        LinearGradient(
            colors: [Color(red: 0.855, green: 0.451, blue: 0.478), ember],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    // MARK: Typography
    static func display(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .serif)
    }

    static func label(_ size: CGFloat, _ weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .default)
    }

    /// Wide-tracked micro caption used for section eyebrows.
    static let eyebrow = Font.system(size: 11, weight: .semibold, design: .default)
}

/// Full-screen atmospheric background with two soft light blooms.
struct VeloraBackdrop: View {
    var animated: Bool = false
    @State private var drift: Bool = false

    var body: some View {
        ZStack {
            Velora.backdrop.ignoresSafeArea()

            RadialGradient(
                colors: [Velora.ember.opacity(0.28), .clear],
                center: .init(x: 0.15, y: drift ? 0.10 : 0.16),
                startRadius: 8,
                endRadius: 380
            )
            .ignoresSafeArea()
            .blendMode(.screen)

            RadialGradient(
                colors: [Velora.gold.opacity(0.20), .clear],
                center: .init(x: 0.92, y: drift ? 0.80 : 0.72),
                startRadius: 8,
                endRadius: 420
            )
            .ignoresSafeArea()
            .blendMode(.screen)
        }
        .onAppear {
            guard animated else { return }
            withAnimation(.easeInOut(duration: 9).repeatForever(autoreverses: true)) {
                drift = true
            }
        }
    }
}


/// Deep-blue cosmos backdrop used when a discovery card has strong zodiac affinity.
struct CosmosBackdrop: View {
    @State private var pulse: Bool = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.015, green: 0.02, blue: 0.08),
                    Color(red: 0.04, green: 0.06, blue: 0.22),
                    Color(red: 0.02, green: 0.03, blue: 0.12)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            RadialGradient(
                colors: [
                    Color(red: 0.25, green: 0.35, blue: 0.95).opacity(pulse ? 0.28 : 0.16),
                    .clear
                ],
                center: .init(x: 0.3, y: 0.25),
                startRadius: 10,
                endRadius: 420
            )
            .ignoresSafeArea()
            .blendMode(.screen)

            RadialGradient(
                colors: [
                    Color(red: 0.35, green: 0.2, blue: 0.85).opacity(pulse ? 0.22 : 0.12),
                    .clear
                ],
                center: .init(x: 0.85, y: 0.7),
                startRadius: 8,
                endRadius: 380
            )
            .ignoresSafeArea()
            .blendMode(.screen)

            CosmosStarField(density: 55)
                .ignoresSafeArea()
                .opacity(0.85)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 4.5).repeatForever(autoreverses: true)) {
                pulse = true
            }
        }
    }
}

/// Deterministic star points for cosmos chrome (no randomness across redraws).
struct CosmosStarField: View {
    var density: Int = 40

    var body: some View {
        GeometryReader { geo in
            Canvas { context, size in
                for i in 0..<density {
                    let seed = Double(i * 97 + 13)
                    let x = (sin(seed) * 0.5 + 0.5) * size.width
                    let y = (cos(seed * 1.37) * 0.5 + 0.5) * size.height
                    let radius = CGFloat(0.6 + Double(i % 4) * 0.45)
                    let opacity = 0.25 + Double(i % 5) * 0.12
                    var path = Path()
                    path.addEllipse(in: CGRect(x: x, y: y, width: radius, height: radius))
                    context.fill(path, with: .color(.white.opacity(opacity)))
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .allowsHitTesting(false)
    }
}

// MARK: - Reusable components

struct GoldButtonStyle: ButtonStyle {
    var filled: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Velora.label(16, .semibold))
            .foregroundStyle(filled ? Velora.inkDeep : Velora.gold)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background {
                if filled {
                    Capsule().fill(Velora.goldSheen)
                } else {
                    Capsule().strokeBorder(Velora.gold.opacity(0.55), lineWidth: 1)
                }
            }
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Velora.label(15, .medium))
            .foregroundStyle(Velora.textSecondary)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Card surface used across profiles, settings and chat.
struct VeloraCard<Content: View>: View {
    var padding: CGFloat = 18
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Velora.surfaceRaised.opacity(0.85))
                    .overlay {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(Velora.hairline.opacity(0.5), lineWidth: 1)
                    }
            }
    }
}

struct SectionEyebrow: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(Velora.eyebrow)
            .tracking(2.2)
            .foregroundStyle(Velora.gold.opacity(0.85))
    }
}

struct Chip: View {
    let text: String
    var icon: String?
    var highlighted: Bool = false

    var body: some View {
        HStack(spacing: 5) {
            if let icon {
                Image(systemName: icon).font(.system(size: 11, weight: .semibold))
            }
            Text(text).font(Velora.label(13, .medium))
        }
        .foregroundStyle(highlighted ? Velora.inkDeep : Velora.textPrimary.opacity(0.9))
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background {
            Capsule()
                .fill(highlighted ? AnyShapeStyle(Velora.goldSheen) : AnyShapeStyle(Color.white.opacity(0.07)))
                .overlay {
                    Capsule().strokeBorder(
                        highlighted ? Color.clear : Velora.hairline.opacity(0.55),
                        lineWidth: 1
                    )
                }
        }
    }
}

/// A selectable pill used in onboarding and preference editors.
struct SelectablePill: View {
    let title: String
    let isSelected: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(Velora.label(14, isSelected ? .semibold : .regular))
                .foregroundStyle(isSelected ? Velora.inkDeep : Velora.textPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity)
                .background {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(isSelected ? AnyShapeStyle(Velora.goldSheen) : AnyShapeStyle(Color.white.opacity(0.05)))
                        .overlay {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(isSelected ? Color.clear : Velora.hairline.opacity(0.5), lineWidth: 1)
                        }
                }
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: isSelected)
    }
}

/// Thin animated ring used for compatibility scores.
struct CompatibilityRing: View {
    let score: Int
    var size: CGFloat = 54
    var tint: LinearGradient = Velora.goldSheen
    @State private var progress: CGFloat = 0

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.white.opacity(0.10), lineWidth: 4)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(tint, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text("\(score)")
                .font(Velora.display(size * 0.34, .semibold))
                .foregroundStyle(Velora.textPrimary)
        }
        .frame(width: size, height: size)
        .onAppear {
            withAnimation(.easeOut(duration: 0.9).delay(0.1)) {
                progress = CGFloat(score) / 100
            }
        }
    }
}

