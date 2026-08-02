//
//  LegalView.swift
//  VELORA
//
//  Terms, privacy policy and the astrology disclaimer, in both languages.
//  These texts are a starting point drafted for VELORA — have them reviewed by
//  a lawyer and hosted publicly before submitting to the App Store.
//

import SwiftUI

enum LegalDocument: String, Identifiable {
    case terms, privacy, zodiac

    var id: String { rawValue }

    var title: String {
        switch self {
        case .terms: T("Terms of Service", "Términos del servicio")
        case .privacy: T("Privacy Policy", "Política de privacidad")
        case .zodiac: T("Zodiac disclaimer", "Aviso sobre el zodiaco")
        }
    }

    var sections: [(String, String)] {
        switch self {
        case .terms: Self.termsSections
        case .privacy: Self.privacySections
        case .zodiac: Self.zodiacSections
        }
    }

    private static var termsSections: [(String, String)] {
        [
            (T("1. Who can use VELORA", "1. Quién puede usar VELORA"),
             T("VELORA is available only to people aged 18 or over. Accounts that appear to belong to minors are removed immediately and permanently.",
               "VELORA está disponible solo para personas de 18 años o más. Las cuentas que parezcan pertenecer a menores se eliminan de inmediato y de forma permanente.")),
            (T("2. Your account", "2. Tu cuenta"),
             T("You are responsible for the accuracy of your profile and for keeping your credentials safe. One person, one account. Impersonation, fake photos and misleading information are grounds for removal.",
               "Eres responsable de la exactitud de tu perfil y de mantener seguras tus credenciales. Una persona, una cuenta. La suplantación, las fotos falsas y la información engañosa son motivo de eliminación.")),
            (T("3. Payment", "3. Pago"),
             T("VELORA includes a free trial period. After it ends, lifetime access requires a single, one-time purchase through Apple's in-app purchase system. This is not a subscription: nothing renews automatically and you are never charged again. Refunds are handled by Apple.",
               "VELORA incluye un período de prueba gratuito. Al terminar, el acceso de por vida requiere una compra única a través del sistema de compras dentro de la app de Apple. No es una suscripción: nada se renueva automáticamente y no se te vuelve a cobrar. Los reembolsos los gestiona Apple.")),
            (T("4. Behaviour", "4. Conducta"),
             T("Harassment, hate speech, threats, nudity sent without consent, solicitation, commercial promotion and any attempt to defraud other members are prohibited. Messages are screened and reports are reviewed.",
               "Están prohibidos el acoso, el discurso de odio, las amenazas, el desnudo enviado sin consentimiento, la solicitación, la promoción comercial y cualquier intento de estafar a otras personas. Los mensajes se revisan y los reportes se atienden.")),
            (T("5. Messaging rules", "5. Reglas de mensajería"),
             T("After a match you may send up to five messages before the other person replies. Once they reply, the conversation is unlimited. Matches with no reply expire automatically as described in the app.",
               "Tras un match puedes enviar hasta cinco mensajes antes de que la otra persona responda. Cuando responde, la conversación es ilimitada. Los matches sin respuesta expiran automáticamente como se describe en la app.")),
            (T("6. Ending your account", "6. Terminar tu cuenta"),
             T("You can delete your account at any time from Settings. Deletion removes your profile, matches and conversations.",
               "Puedes eliminar tu cuenta en cualquier momento desde Ajustes. La eliminación borra tu perfil, tus matches y tus conversaciones.")),
            (T("7. No guarantees", "7. Sin garantías"),
             T("VELORA helps you meet people; it does not guarantee matches, replies or relationships. Always meet new people in public places and tell someone you trust where you are going.",
               "VELORA te ayuda a conocer personas; no garantiza matches, respuestas ni relaciones. Conoce siempre a gente nueva en lugares públicos y avisa a alguien de confianza a dónde vas."))
        ]
    }

    private static var privacySections: [(String, String)] {
        [
            (T("What we collect", "Qué recopilamos"),
             T("Account details (email or Apple identifier), your profile content, your preferences, your private questionnaire answers, an approximate city-level location, and safety records such as blocks and reports.",
               "Datos de la cuenta (correo o identificador de Apple), el contenido de tu perfil, tus preferencias, tus respuestas privadas del cuestionario, una ubicación aproximada a nivel de ciudad y registros de seguridad como bloqueos y reportes.")),
            (T("What we never do", "Qué nunca hacemos"),
             T("We do not publish your exact location, your date of birth, or your questionnaire answers. We do not sell your data, and we do not use your zodiac sign to infer health, religion, orientation or any other sensitive attribute.",
               "No publicamos tu ubicación exacta, tu fecha de nacimiento ni tus respuestas del cuestionario. No vendemos tus datos y no usamos tu signo zodiacal para inferir salud, religión, orientación ni ningún otro dato sensible.")),
            (T("Location", "Ubicación"),
             T("Distances are computed from a coarse location and are rounded before being shown. Precise coordinates are never displayed to other members.",
               "Las distancias se calculan a partir de una ubicación aproximada y se redondean antes de mostrarse. Las coordenadas precisas nunca se muestran a otras personas.")),
            (T("Passwords", "Contraseñas"),
             T("Passwords are never stored in readable form. Sign in with Apple avoids sharing your email address entirely if you choose to hide it.",
               "Las contraseñas nunca se guardan en forma legible. Iniciar sesión con Apple evita compartir tu correo si eliges ocultarlo.")),
            (T("Your rights", "Tus derechos"),
             T("You can review, correct, export or delete your data. Deleting your account from Settings removes your personal data, keeping only the minimum records required for safety and legal obligations.",
               "Puedes revisar, corregir, exportar o eliminar tus datos. Eliminar tu cuenta desde Ajustes borra tus datos personales y conserva solo los registros mínimos exigidos por seguridad y obligaciones legales."))
        ]
    }

    private static var zodiacSections: [(String, String)] {
        [
            (T("Entertainment only", "Solo entretenimiento"), ZodiacCompatibility.disclaimer),
            (T("Never a filter you didn't choose", "Nunca un filtro que no elegiste"),
             T("Your sign is calculated from your birth date and is shown only if you allow it. Astrology never overrides your mandatory preferences for age, distance, gender, orientation, location or relationship goal.",
               "Tu signo se calcula a partir de tu fecha de nacimiento y solo se muestra si lo permites. La astrología nunca anula tus preferencias obligatorias de edad, distancia, género, orientación, ubicación u objetivo de relación.")),
            (T("A light weight", "Un peso reducido"),
             T("Zodiac affinity contributes a small, optional part of the overall compatibility score, and can be disabled completely without affecting any other feature.",
               "La afinidad zodiacal aporta una parte pequeña y opcional de la compatibilidad general, y puede desactivarse por completo sin afectar a ninguna otra función."))
        ]
    }
}

struct LegalView: View {
    let document: LegalDocument
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                VeloraBackdrop()
                ScrollView {
                    VStack(alignment: .leading, spacing: 22) {
                        Text(document.title)
                            .font(Velora.display(30))
                            .foregroundStyle(Velora.textPrimary)

                        ForEach(Array(document.sections.enumerated()), id: \.offset) { _, section in
                            VStack(alignment: .leading, spacing: 8) {
                                Text(section.0)
                                    .font(Velora.label(15, .semibold))
                                    .foregroundStyle(Velora.gold)
                                Text(section.1)
                                    .font(Velora.label(14, .regular))
                                    .foregroundStyle(Velora.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }

                        Text(T("Draft text prepared for VELORA. Have it reviewed by a lawyer and published at a public URL before submitting to the App Store.",
                               "Texto preliminar preparado para VELORA. Revísalo con un abogado y publícalo en una URL pública antes de enviarlo a la App Store."))
                            .font(Velora.label(11, .regular))
                            .foregroundStyle(Velora.textMuted)
                            .padding(.top, 10)
                            .padding(.bottom, 40)
                    }
                    .padding(24)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(T("Done", "Listo")) { dismiss() }
                        .foregroundStyle(Velora.gold)
                }
            }
            .toolbarBackground(Velora.ink, for: .navigationBar)
        }
        .preferredColorScheme(.dark)
    }
}

