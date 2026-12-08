import Accessibility
import Foundation
import SwiftUI
import Observation
import PorcieCore

enum Route: Hashable {
    case dozy
    case zjedene
    case dish(UUID)
}

struct UndoBanner: Identifiable {
    let id = UUID()
    let dishUID: UUID
    let eventUID: UUID
    let portionsLeft: Int

    var text: String { SlovakText.bannerText(portionsLeft: portionsLeft) }
}

/// Navigation, the undo banner and a shared "now" for freshness texts.
@Observable
@MainActor
final class AppRouter {
    var path: [Route] = []
    var showAddDish = false
    var banner: UndoBanner?
    /// Increments on every eat, drives `.sensoryFeedback(.success)`.
    var eatTick = 0
    /// Increments when the app returns after > 5 min, so open sheets close themselves.
    var resetTick = 0
    var now = Date()

    private var hideTask: Task<Void, Never>?

    func didEat(dishUID: UUID, eventUID: UUID, portionsLeft: Int) {
        eatTick += 1
        withAnimation(.snappy) {
            banner = UndoBanner(dishUID: dishUID, eventUID: eventUID, portionsLeft: portionsLeft)
        }
        AccessibilityNotification.Announcement(SlovakText.bannerAnnouncement(portionsLeft: portionsLeft)).post()
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            withAnimation(.snappy) { self?.banner = nil }
        }
    }

    func hideBanner() {
        hideTask?.cancel()
        withAnimation(.snappy) { banner = nil }
    }

    func removeDishRoute(_ uid: UUID) {
        guard let index = path.firstIndex(of: .dish(uid)) else { return }
        path.removeSubrange(index...)
    }

    func didDeleteDish(_ uid: UUID) {
        removeDishRoute(uid)
        if banner?.dishUID == uid { hideBanner() }
    }

    /// NFC tag → "Open App": always land on Prehľad.
    func resetToHome() {
        path = []
        showAddDish = false
        resetTick += 1
    }
}
