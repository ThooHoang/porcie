import SwiftUI
import SwiftData
import PorcieCore

/// Screens 4–5 (Nové jedlo) and the v1 "Upraviť" form, which reuses the same layout prefilled.
struct DishFormView: View {
    enum Mode {
        case new
        case edit(Dish)
    }

    private enum Focus: Hashable {
        case name, weight, portions
    }

    let mode: Mode

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \FoodContainer.createdAt) private var containers: [FoodContainer]
    @Query private var allDishes: [Dish]

    @State private var name: String
    @State private var selected: FoodContainer?
    @State private var grossText: String
    @State private var portionsText: String
    @State private var cookedDate: CivilDate
    @State private var shelfLife: Int
    /// Once Adam touches the stepper, typing a name no longer overrides it.
    @State private var shelfTouched: Bool
    @State private var touched: Set<DishField> = []
    @State private var showDiscard = false
    @State private var showNewContainer = false
    @State private var saveFailed = false
    /// Edit only: `false` = keep the dish's saved container snapshot (name + tare);
    /// `true` once Adam taps a container, which then uses that container's current tare.
    @State private var containerPicked = false
    @FocusState private var focus: Focus?

    private let initial: Snapshot

    private struct Snapshot: Equatable {
        var name: String
        var containerID: UUID?
        var containerPicked: Bool
        var gross: String
        var portions: String
        var cooked: CivilDate
        var shelf: Int
    }

    init(mode: Mode) {
        self.mode = mode
        let today = CivilDate(.now, calendar: .current)
        switch mode {
        case .new:
            _name = State(initialValue: "")
            _selected = State(initialValue: nil)
            _grossText = State(initialValue: "")
            _portionsText = State(initialValue: "") // never prefilled (on purpose)
            _cookedDate = State(initialValue: today)
            _shelfLife = State(initialValue: Freshness.defaultShelfLifeDays)
            _shelfTouched = State(initialValue: false)
            initial = Snapshot(name: "", containerID: nil, containerPicked: false, gross: "", portions: "", cooked: today,
                               shelf: Freshness.defaultShelfLifeDays)
        case .edit(let dish):
            _name = State(initialValue: dish.name)
            _selected = State(initialValue: dish.container)
            _grossText = State(initialValue: String(dish.grossGrams))
            _portionsText = State(initialValue: String(dish.portionsTotal))
            _cookedDate = State(initialValue: dish.cookedDate)
            _shelfLife = State(initialValue: dish.shelfLifeDays)
            _shelfTouched = State(initialValue: true)
            initial = Snapshot(name: dish.name, containerID: dish.container?.uid, containerPicked: false,
                               gross: String(dish.grossGrams),
                               portions: String(dish.portionsTotal), cooked: dish.cookedDate, shelf: dish.shelfLifeDays)
        }
    }

    // MARK: Derived

    private var editingDish: Dish? {
        if case .edit(let d) = mode { return d }
        return nil
    }

    private var isEdit: Bool { editingDish != nil }

    /// Container name + tare used for validation, preview and save.
    /// Editing: the dish's snapshot until Adam explicitly picks a container.
    private var effectiveContainer: (name: String, tare: Int)? {
        if let dish = editingDish, !containerPicked { return (dish.containerName, dish.tareGrams) }
        guard let selected else { return nil }
        return (selected.name, selected.tareGrams)
    }

    private func pick(_ c: FoodContainer) {
        selected = c
        containerPicked = true
        touched.insert(.container)
    }

    private var draft: DishDraft {
        DishDraft(name: name, containerName: effectiveContainer?.name, tareGrams: effectiveContainer?.tare,
                  grossGrams: NumberInput.value(grossText), portionsTotal: NumberInput.value(portionsText),
                  cookedDate: cookedDate, shelfLifeDays: shelfLife)
    }

    private var errors: [DishField: DishInputError] {
        DishValidation.errors(draft, now: .now, calendar: .current)
    }

    private var isValid: Bool { errors.isEmpty }

    private var isDirty: Bool {
        Snapshot(name: name, containerID: selected?.uid, containerPicked: containerPicked, gross: grossText,
                 portions: portionsText,
                 cooked: cookedDate, shelf: shelfLife) != initial
    }

    private func visibleError(_ field: DishField) -> DishInputError? {
        guard touched.contains(field) else { return nil }
        return errors[field]
    }

    private var resultGrams: Int? {
        guard let tare = effectiveContainer?.tare, let g = NumberInput.value(grossText),
              let p = NumberInput.value(portionsText), PortionMath.portionsRange.contains(p) else { return nil }
        return PortionMath.gramsPerPortion(grossGrams: g, tareGrams: tare, portions: p)
    }

    private var formula: String? {
        guard resultGrams != nil, let tare = effectiveContainer?.tare, let g = NumberInput.value(grossText),
              let p = NumberInput.value(portionsText) else { return nil }
        return PortionMath.formula(grossGrams: g, tareGrams: tare, portions: p)
    }

    private var suggestions: [NameUse] {
        let uses = allDishes
            .filter { $0.uid != editingDish?.uid }
            .map { NameUse(name: $0.name, date: $0.createdAt, containerKey: $0.container?.uid.uuidString) }
        return RecentNames.suggestions(from: uses, now: .now, calendar: .current)
    }

    private var cookedRange: ClosedRange<Date> {
        let cal = Calendar.current
        let today = CivilDate(.now, calendar: cal)
        var lower = today.adding(days: -14)
        if let d = editingDish?.cookedDate, d < lower { lower = d }
        return lower.date(in: cal)...today.date(in: cal)
    }

    /// The picker works with `Date`; the form keeps the picked civil day.
    private var cookedBinding: Binding<Date> {
        Binding(get: { cookedDate.date(in: .current) },
                set: { cookedDate = CivilDate($0, calendar: .current) })
    }

    // MARK: Body

    var body: some View {
        NavigationStack {
            Form {
                nameSection
                containerSection
                weighingSection
                shelfLifeSection
            }
            .navigationTitle(isEdit ? "Upraviť jedlo" : "Nové jedlo")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Zrušiť", systemImage: "xmark") {
                        if isDirty { showDiscard = true } else { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Uložiť", systemImage: "checkmark") { save() }
                        .disabled(!isValid)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    if focus == .weight || focus == .name {
                        Button("Ďalej") { focus = focus == .name ? .weight : .portions }
                    }
                    Button("Hotovo") { focus = nil }
                }
            }
            .confirmationDialog(isEdit ? "Zahodiť zmeny?" : "Zahodiť jedlo?", isPresented: $showDiscard,
                                titleVisibility: .visible) {
                Button("Zahodiť", role: .destructive) { dismiss() }
                Button("Pokračovať v úpravách", role: .cancel) {}
            }
            .onChange(of: focus) { old, _ in
                switch old {
                case .name: touched.insert(.name)
                case .weight: touched.insert(.weight)
                case .portions: touched.insert(.portions)
                case nil: break
                }
            }
            .onChange(of: name) { _, newName in
                if !shelfTouched { shelfLife = ShelfLifeStore.load().days(for: newName) }
            }
            .task {
                guard !isEdit else { return }
                try? await Task.sleep(for: .milliseconds(500))
                focus = .name
            }
            .sheet(isPresented: $showNewContainer) {
                ContainerFormView(mode: .new) { created in
                    pick(created)
                }
            }
            .saveErrorAlert(isPresented: $saveFailed)
        }
        .presentationDetents([.large])
        .interactiveDismissDisabled(isDirty)
    }

    // MARK: Sections

    private var nameSection: some View {
        Section {
            TextField("Napr. cestoviny s kuracím", text: $name)
                .focused($focus, equals: .name)
                .submitLabel(.next)
                .textInputAutocapitalization(.sentences)
                .onSubmit { focus = .weight }
            if !suggestions.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(suggestions.enumerated()), id: \.offset) { _, use in
                            chip(use)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        } header: {
            Text("Názov")
        } footer: {
            if let e = visibleError(.name) { ErrorText(message: e.message) }
        }
    }

    @ViewBuilder
    private func chip(_ use: NameUse) -> some View {
        let isSelected = ShelfLifeMemory.key(for: use.name) == ShelfLifeMemory.key(for: name)
        let action: () -> Void = {
            name = use.name
            if let key = use.containerKey, let c = containers.first(where: { $0.uid.uuidString == key }),
               c.uid != selected?.uid {
                pick(c)
            }
            shelfLife = ShelfLifeStore.load().days(for: use.name)
        }
        if isSelected {
            Button(use.name, action: action)
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                .foregroundStyle(Color.porcieOnAccent)
        } else {
            Button(use.name, action: action)
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
        }
    }

    private var containerSection: some View {
        Section {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                ForEach(containers) { c in
                    Button {
                        pick(c)
                    } label: {
                        ContainerTile(container: c, isSelected: selected?.uid == c.uid)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(c.name), \(SlovakText.gramsSpoken(c.tareGrams))")
                    .accessibilityAddTraits(selected?.uid == c.uid ? [.isSelected, .isButton] : .isButton)
                }
                Button {
                    showNewContainer = true
                } label: {
                    NewContainerTile()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Nová dóza")
            }
            .padding(.vertical, 6)
        } header: {
            Text("Dóza")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if let e = visibleError(.container) { ErrorText(message: e.message) }
                if let dish = editingDish, !containerPicked,
                   dish.container?.tareGrams != dish.tareGrams || dish.container?.name != dish.containerName {
                    Text("Počíta sa s dózou, ako bola pri uložení jedla: \(dish.containerName) · \(SKFormat.grams(dish.tareGrams)). Ťukni na dózu, ak chceš jej novú váhu.")
                }
            }
        }
    }

    private var weighingSection: some View {
        Section {
            LabeledContent("Váha s dózou") {
                GramsField(placeholder: "0", text: $grossText, focus: $focus, field: Focus.weight,
                           showsError: visibleError(.weight) != nil)
            }
            LabeledContent("Počet porcií") {
                GramsField(placeholder: "napr. 4", text: $portionsText, focus: $focus, field: Focus.portions,
                           unit: nil, showsError: visibleError(.portions) != nil, maxDigits: 2)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(resultGrams.map(SKFormat.portionGrams) ?? "–\u{00A0}g")
                        .font(.largeTitle.bold())
                        .monospacedDigit()
                        .foregroundStyle(resultGrams == nil ? Color.porcieSecondaryText : Color.accentColor)
                        .contentTransition(.numericText())
                    Text("/ porcia")
                        .foregroundStyle(Color.porcieSecondaryText)
                }
                Text(formula ?? "Doplň váhu a počet porcií.")
                    .font(.subheadline)
                    .monospacedDigit()
                    .foregroundStyle(Color.porcieSecondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .animation(.snappy, value: resultGrams)
            .accessibilityElement(children: .combine)
        } header: {
            Text("Váženie")
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                if let e = visibleError(.weight) { ErrorText(message: e.message) }
                if let e = visibleError(.portions) { ErrorText(message: e.message) }
                if let dish = editingDish {
                    editNotes(dish)
                }
            }
        }
    }

    /// How the edit interacts with eaten portions and a recalculation (shown live).
    @ViewBuilder
    private func editNotes(_ dish: Dish) -> some View {
        let state = dish.state
        if let total = NumberInput.value(portionsText), PortionMath.portionsRange.contains(total), state.portionsEaten > 0 {
            Text(SlovakText.editPortionsNote(eaten: state.portionsEaten, leftAfterSave: state.previewEdit(portionsTotal: total)))
        }
        if dish.hasRecalc {
            Text(SlovakText.editRecalcNote(grams: dish.gramsPerPortion))
        }
    }

    private var shelfLifeSection: some View {
        let eatBy = Freshness.eatBy(cookedDay: cookedDate, shelfLifeDays: shelfLife)
        let daysLeft = Freshness.daysLeft(eatBy: eatBy, now: .now, calendar: .current)
        let shelfBinding = Binding<Int>(get: { shelfLife }, set: { shelfLife = $0; shelfTouched = true })
        return Section {
            DatePicker("Uvarené", selection: cookedBinding, in: cookedRange, displayedComponents: .date)
            Stepper(value: shelfBinding, in: Freshness.shelfLifeRange) {
                Text(SlovakText.shelfLifeLabel(shelfLife))
                    .monospacedDigit()
            }
        } header: {
            Text("Trvanlivosť")
        } footer: {
            Text(SlovakText.formEatBy(daysLeft: daysLeft, eatBy: eatBy))
        }
    }

    // MARK: Save

    private func save() {
        touched = Set(DishField.allCases)
        guard case .success(let input) = DishValidation.validate(draft, now: .now, calendar: .current) else { return }
        do {
            switch mode {
            case .new:
                guard let container = selected else { return }
                try DishActions.create(input, container: container, context: context)
            case .edit(let dish):
                // No container picked: keep the dish's link and snapshot as they are.
                try DishActions.edit(dish, input: input, container: containerPicked ? selected : nil, context: context)
            }
        } catch {
            saveFailed = true // keep the form open with everything Adam typed
            return
        }
        ShelfLifeStore.remember(input.shelfLifeDays, for: input.name)
        dismiss()
    }
}

struct ContainerTile: View {
    let container: FoodContainer
    let isSelected: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Color.clear
                .aspectRatio(4.0 / 3.0, contentMode: .fit)
                .overlay { ContainerPhoto(data: container.photo) }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.accentColor, lineWidth: isSelected ? 3 : 0)
                }
                .overlay(alignment: .topTrailing) {
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .symbolRenderingMode(.palette)
                            .foregroundStyle(Color.porcieOnAccent, Color.accentColor)
                            .font(.title3)
                            .padding(4)
                    }
                }
            Text(container.name)
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
            Text(SKFormat.grams(container.tareGrams))
                .font(.caption)
                .foregroundStyle(Color.porcieSecondaryText)
        }
        .contentShape(Rectangle())
    }
}

struct NewContainerTile: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Color.clear
                .aspectRatio(4.0 / 3.0, contentMode: .fit)
                .overlay {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.accentColor.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        .overlay {
                            Image(systemName: "plus")
                                .font(.title2.weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                        }
                }
            Text("Nová dóza")
                .font(.footnote.weight(.semibold))
                .lineLimit(1)
            Text(" ")
                .font(.caption)
                .accessibilityHidden(true)
        }
        .contentShape(Rectangle())
    }
}
