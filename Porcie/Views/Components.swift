import SwiftUI
import UIKit
import PorcieCore

// MARK: Colors (asset catalog, light + dark; see SPEC §10)

extension Color {
    static let porcieOnAccent = Color("OnAccent")
    static let porcieToday = Color("Today")
    static let porcieExpired = Color("Expired")
    static let porcieSecondaryText = Color("SecondaryText")

    static func urgency(_ u: Urgency) -> Color {
        switch u {
        case .ok: return .primary
        case .today: return .porcieToday
        case .expired: return .porcieExpired
        }
    }
}

extension Urgency {
    var symbol: String? {
        switch self {
        case .ok: return nil
        case .today: return "clock.fill"
        case .expired: return "exclamationmark.circle.fill"
        }
    }
}

// MARK: iOS 26 Liquid Glass with iOS 17 fallbacks

extension View {
    @ViewBuilder
    func porcieGlassCapsule() -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: .capsule)
        } else {
            self.background(.regularMaterial, in: Capsule())
                .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
        }
    }

    @ViewBuilder
    func porcieProminentToolbarButton() -> some View {
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glassProminent)
        } else {
            self.buttonStyle(.borderedProminent).buttonBorderShape(.circle)
        }
    }
}

// MARK: Photo / placeholder

struct ContainerPhoto: View {
    let data: Data?
    var symbolFont: Font = .title2

    var body: some View {
        if let data, let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            ZStack {
                Rectangle().fill(.fill.tertiary)
                Image(systemName: "takeoutbag.and.cup.and.straw")
                    .font(symbolFont)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Fixed-size rounded thumbnail.
struct ContainerThumb: View {
    let data: Data?
    var size: CGFloat = 64
    var cornerRadius: CGFloat = 12

    var body: some View {
        ContainerPhoto(data: data)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .accessibilityHidden(true)
    }
}

// MARK: Number field (.numberPad, digits only)

struct GramsField<F: Hashable>: View {
    let placeholder: String
    @Binding var text: String
    var focus: FocusState<F?>.Binding
    let field: F
    var unit: String? = "g"
    var showsError = false
    var maxDigits = 5

    var body: some View {
        HStack(spacing: 6) {
            if showsError {
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(Color.porcieExpired)
                    .accessibilityHidden(true)
            }
            TextField(placeholder, text: $text)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .foregroundStyle(showsError ? Color.porcieExpired : Color.primary)
                .focused(focus, equals: field)
                .onChange(of: text) { _, newValue in
                    let clean = NumberInput.sanitize(newValue, maxDigits: maxDigits)
                    if clean != newValue { text = clean }
                }
            if let unit {
                Text(unit).foregroundStyle(Color.porcieSecondaryText)
            }
        }
    }
}

/// Inline error line for section footers.
struct ErrorText: View {
    let message: String

    var body: some View {
        Label(message, systemImage: "exclamationmark.circle.fill")
            .foregroundStyle(Color.porcieExpired)
            .font(.footnote)
    }
}

// MARK: Save error alert

extension View {
    /// Shown when `DishActions` could not save (the change was rolled back, nothing is half-saved).
    func saveErrorAlert(isPresented: Binding<Bool>) -> some View {
        alert("Nepodarilo sa uložiť", isPresented: isPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Nepodarilo sa uložiť zmenu, nič sa nezmenilo. Skús to znova. Ak to nepomôže, zatvor a znova otvor appku.")
        }
    }
}

// MARK: Undo banner (the only custom view, SPEC §6.3)

struct UndoBannerView: View {
    let text: String
    let undo: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle")
                .font(.title3)
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline.weight(.medium))
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Button("Späť", systemImage: "arrow.uturn.backward", action: undo)
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.borderless)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(minHeight: 52)
        .porcieGlassCapsule()
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }
}
