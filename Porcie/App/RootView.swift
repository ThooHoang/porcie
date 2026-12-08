import SwiftUI
import SwiftData

struct RootView: View {
    @State private var router = AppRouter()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var context
    @State private var backgroundedAt: Date?
    @State private var saveFailed = false

    /// After this long in the background the app always reopens on Prehľad (NFC tag flow).
    private let resetAfter: TimeInterval = 5 * 60

    var body: some View {
        NavigationStack(path: $router.path) {
            PrehladView()
                .navigationDestination(for: Route.self) { route in
                    switch route {
                    case .dozy: DozyView()
                    case .zjedene: ZjedeneView()
                    case .dish(let uid): DetailView(dishUID: uid)
                    }
                }
        }
        .safeAreaInset(edge: .bottom) {
            if let banner = router.banner {
                UndoBannerView(text: banner.text) {
                    guard router.banner?.id == banner.id else { return }
                    do {
                        try DishActions.undo(banner, context: context)
                        router.hideBanner()
                    } catch {
                        saveFailed = true
                    }
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .saveErrorAlert(isPresented: $saveFailed)
        .sensoryFeedback(.success, trigger: router.eatTick)
        .environment(router)
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                backgroundedAt = .now
            case .active:
                if let t = backgroundedAt, Date().timeIntervalSince(t) > resetAfter {
                    router.hideBanner()
                    router.resetToHome()
                }
                backgroundedAt = nil
                router.now = .now
            default:
                break
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            router.now = .now
        }
    }
}
