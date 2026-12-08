import SwiftUI
import SwiftData
import PorcieCore

/// Screen 6: one dish.
struct DetailView: View {
    let dishUID: UUID
    @Query private var matchingDishes: [Dish]
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @State private var showRecalc = false
    @State private var showEdit = false
    @State private var confirmArchive = false
    @State private var confirmDelete = false
    @State private var saveFailed = false
    @ScaledMetric(relativeTo: .largeTitle) private var heroSize: CGFloat = 64

    init(dishUID: UUID) {
        self.dishUID = dishUID
        _matchingDishes = Query(filter: #Predicate<Dish> { $0.uid == dishUID })
    }

    var body: some View {
        Group {
            if router.path.contains(.dish(dishUID)),
               let dish = matchingDishes.first, dish.modelContext != nil {
                content(dish)
            } else {
                Color.clear
            }
        }
        .onChange(of: router.resetTick) { _, _ in
            showRecalc = false
            showEdit = false
        }
        .saveErrorAlert(isPresented: $saveFailed)
    }

    private func attempt(_ action: () throws -> Void) {
        do { try action() } catch { saveFailed = true }
    }

    private func content(_ dish: Dish) -> some View {
        List {
            Section { hero(dish) }
                .listRowInsets(EdgeInsets(top: 16, leading: 20, bottom: 16, trailing: 20))

            if let archivedAt = dish.archivedAt {
                Section {
                    Label(SlovakText.finishedSubtitle(archivedAt: archivedAt, eaten: dish.portionsEaten,
                                                      now: router.now, calendar: .current),
                          systemImage: "checkmark.circle")
                        .foregroundStyle(Color.porcieSecondaryText)
                } footer: {
                    Text("Jedlo je v zozname Zjedené. Zjedenú porciu z histórie vymažeš potiahnutím doľava.")
                }
            } else {
                Section {
                    Button("Prepočítať podľa váhy", systemImage: "scalemass") { showRecalc = true }
                    Button("Hotovo, zjedené", systemImage: "checkmark.circle") {
                        if dish.portionsLeft > 0 { confirmArchive = true } else { archive(dish) }
                    }
                }
            }

            Section("História") {
                ForEach(dish.historyEvents) { event in
                    HistoryRow(event: event, dish: dish, now: router.now)
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            if event.kind == .ate {
                                Button("Vymazať", systemImage: "trash", role: .destructive) {
                                    attempt {
                                        try DishActions.undoEat(event, of: dish, context: context)
                                        router.hideBanner()
                                    }
                                }
                            }
                        }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(dish.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Viac", systemImage: "ellipsis") {
                    if dish.archivedAt == nil {
                        Button("Upraviť", systemImage: "pencil") { showEdit = true }
                    }
                    Button("Vymazať jedlo", systemImage: "trash", role: .destructive) { confirmDelete = true }
                }
            }
        }
        .confirmationDialog("Presunúť do hotových?", isPresented: $confirmArchive, titleVisibility: .visible) {
            Button("Hotovo, zjedené") { archive(dish) }
        } message: {
            Text(SlovakText.archiveConfirmMessage(portionsLeft: dish.portionsLeft))
        }
        .confirmationDialog(SlovakText.deleteDishMessage(name: dish.name), isPresented: $confirmDelete,
                            titleVisibility: .visible) {
            Button("Vymazať", role: .destructive) { deleteDish() }
        }
        .sheet(isPresented: $showRecalc) {
            PrepocitatView(dish: dish)
        }
        .sheet(isPresented: $showEdit) {
            DishFormView(mode: .edit(dish))
        }
        .onChange(of: dish.archivedAt) { oldValue, newValue in
            // Last portion eaten, edited down to zero, or "Hotovo": back to Prehľad (undo stays available).
            if oldValue == nil && newValue != nil { router.removeDishRoute(dishUID) }
        }
    }

    private func hero(_ dish: Dish) -> some View {
        let cal = Calendar.current
        let daysLeft = dish.daysLeft(now: router.now, calendar: cal)
        let urgency = Freshness.urgency(daysLeft: daysLeft)
        let eatBy = SlovakText.detailEatBy(daysLeft: daysLeft, eatBy: dish.eatBy)
        let grams = dish.gramsPerPortion

        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Jedna porcia")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.porcieSecondaryText)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(SKFormat.portionNumber(grams))
                        .font(.system(size: heroSize, weight: .bold))
                        .monospacedDigit()
                        .contentTransition(.numericText(value: Double(grams)))
                        .animation(.snappy, value: grams)
                    Text("g")
                        .font(.title.bold())
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(SlovakText.portionGramsSpoken(grams))
            }

            Grid(alignment: .topLeading, horizontalSpacing: 24, verticalSpacing: 2) {
                GridRow {
                    Text("Ostávajú").textCase(.uppercase)
                    Text("Zjesť do").textCase(.uppercase)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.porcieSecondaryText)
                GridRow {
                    Text(SlovakText.portionsCount(dish.portionsLeft))
                        .contentTransition(.numericText(value: Double(dish.portionsLeft)))
                    HStack(spacing: 4) {
                        if let symbol = urgency.symbol {
                            Image(systemName: symbol).accessibilityHidden(true)
                        }
                        Text(eatBy.value)
                    }
                    .foregroundStyle(Color.urgency(urgency))
                }
                .font(.title3.bold())
                GridRow {
                    Text("pôvodne \(dish.portionsTotal)")
                    Text(eatBy.subtitle)
                }
                .font(.footnote)
                .foregroundStyle(Color.porcieSecondaryText)
            }

            if dish.archivedAt == nil {
                Button {
                    attempt { try DishActions.eat(dish, context: context, router: router) }
                } label: {
                    Label("Zjedol som porciu", systemImage: "fork.knife")
                        .fontWeight(.semibold)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .foregroundStyle(Color.porcieOnAccent)
                .disabled(dish.portionsLeft == 0)
            }
        }
    }

    private func archive(_ dish: Dish) {
        attempt { try DishActions.archive(dish, context: context) }
    }

    private func deleteDish() {
        attempt {
            try DishActions.delete(dishUID, context: context)
            router.didDeleteDish(dishUID)
        }
    }
}

struct HistoryRow: View {
    let event: DishEvent
    let dish: Dish
    let now: Date

    var body: some View {
        let cal = Calendar.current
        let p = parts(cal: cal)
        HStack(spacing: 12) {
            Image(systemName: p.symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(p.color)
                .frame(width: 32, height: 32)
                .background(p.color.opacity(0.15), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(p.title)
                Text(p.subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Color.porcieSecondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Text(p.trailing)
                .monospacedDigit()
                .foregroundStyle(Color.porcieSecondaryText)
        }
        .accessibilityElement(children: .combine)
    }

    private struct Parts {
        let symbol: String
        let color: Color
        let title: String
        let subtitle: String
        let trailing: String
    }

    private func parts(cal: Calendar) -> Parts {
        let stamp = SlovakText.historyTimestamp(event.date, now: now, calendar: cal)
        switch event.kind {
        case .ate:
            return Parts(symbol: "fork.knife", color: .accentColor, title: "Zjedená porcia", subtitle: stamp,
                         trailing: event.grams.map(SKFormat.portionGrams) ?? "")
        case .recalculated:
            let change = (event.oldGrams != nil && event.grams != nil)
                ? SlovakText.recalcChange(old: event.oldGrams!, new: event.grams!) : ""
            return Parts(symbol: "scalemass", color: .blue, title: "Prepočítané", subtitle: stamp, trailing: change)
        case .edited:
            var change = ""
            if let o = event.oldGrams, let n = event.grams, o != n { change = SlovakText.recalcChange(old: o, new: n) }
            return Parts(symbol: "pencil", color: .gray, title: "Upravené", subtitle: stamp, trailing: change)
        case .cooked:
            let day = SlovakText.historyDay(dish.cookedDate, today: CivilDate(now, calendar: cal))
            return Parts(symbol: "frying.pan", color: .orange, title: "Uvarené · \(dish.containerName)",
                         subtitle: day + " · " + SlovakText.grossWithContainer(dish.grossGrams),
                         trailing: "\(dish.portionsTotal) ×")
        case .archived:
            return Parts(symbol: "checkmark.circle", color: .gray, title: "Hotovo", subtitle: stamp, trailing: "")
        }
    }
}

/// Screen 7: re-weigh the box and recompute the portion size.
struct PrepocitatView: View {
    let dish: Dish
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var grossText = ""
    @State private var portionsLeft: Int
    private enum Field: Hashable { case weight }
    @FocusState private var focus: Field?
    @State private var weightTouched = false
    @State private var saveFailed = false

    init(dish: Dish) {
        self.dish = dish
        _portionsLeft = State(initialValue: min(max(dish.portionsLeft, 1), max(dish.portionsTotal, 1)))
    }

    private var gross: Int? { NumberInput.value(grossText) }

    private var preview: Result<Int, DishStateError>? {
        guard let gross else { return nil }
        return dish.state.recalcPreview(grossGrams: gross, portionsLeft: portionsLeft)
    }

    private var newGrams: Int? {
        if case .success(let g)? = preview { return g }
        return nil
    }

    private var errorMessage: String? {
        guard weightTouched, case .failure(let err)? = preview else { return nil }
        switch err {
        case .recalcWeightTooHigh: return DishInputError.weightTooHigh.message
        case .recalcWeightNotAboveTare(let tare): return SlovakText.weightBelowTare(tareGrams: tare)
        default: return nil
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Váha teraz s dózou") {
                        GramsField(placeholder: "0", text: $grossText, focus: $focus, field: Field.weight,
                                   showsError: errorMessage != nil)
                    }
                    LabeledContent("Dóza", value: "\(dish.containerName) · \(SKFormat.grams(dish.tareGrams))")
                    Stepper(value: $portionsLeft, in: 1...max(1, dish.portionsTotal)) {
                        HStack {
                            Text("Ostávajú porcie")
                            Spacer()
                            Text("\(portionsLeft)").monospacedDigit().foregroundStyle(Color.porcieSecondaryText)
                        }
                    }
                } footer: {
                    if let errorMessage { ErrorText(message: errorMessage) }
                }

                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(newGrams.map(SKFormat.portionGrams) ?? "–\u{00A0}g")
                                .font(.largeTitle.bold())
                                .monospacedDigit()
                                .foregroundStyle(newGrams == nil ? Color.porcieSecondaryText : Color.accentColor)
                                .contentTransition(.numericText())
                            Text("/ porcia").foregroundStyle(Color.porcieSecondaryText)
                            Spacer()
                            Text("predtým \(SKFormat.portionGrams(dish.gramsPerPortion))")
                                .font(.subheadline)
                                .foregroundStyle(Color.porcieSecondaryText)
                        }
                        if let gross, newGrams != nil,
                           let f = PortionMath.formula(grossGrams: gross, tareGrams: dish.tareGrams, portions: portionsLeft) {
                            Text(f)
                                .font(.subheadline)
                                .monospacedDigit()
                                .foregroundStyle(Color.porcieSecondaryText)
                        }
                    }
                    .animation(.snappy, value: newGrams)
                    .accessibilityElement(children: .combine)
                } footer: {
                    Text("Odváž dózu so zvyškom jedla, s vekom ako pri prvom vážení.")
                }
            }
            .navigationTitle("Prepočítať")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Zrušiť", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Uložiť", systemImage: "checkmark") { save() }
                        .disabled(newGrams == nil)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Hotovo") { focus = nil }
                }
            }
            .onChange(of: focus) { old, new in
                if old == .weight && new != .weight { weightTouched = true }
            }
            .task {
                try? await Task.sleep(for: .milliseconds(400))
                focus = .weight
            }
            .saveErrorAlert(isPresented: $saveFailed)
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        guard let gross, newGrams != nil else { return }
        do {
            if try DishActions.recalculate(dish, grossGrams: gross, portionsLeft: portionsLeft, context: context) {
                dismiss()
            }
        } catch {
            saveFailed = true // the sheet stays open with the values Adam typed
        }
    }
}
