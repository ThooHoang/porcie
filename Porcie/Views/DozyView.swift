import SwiftUI
import SwiftData
import PhotosUI
import UIKit
import PorcieCore

/// Screen 8: container library.
struct DozyView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @Query(sort: \FoodContainer.createdAt) private var containers: [FoodContainer]
    @State private var showNew = false
    @State private var editing: FoodContainer?
    @State private var deleting: FoodContainer?
    @State private var saveFailed = false

    var body: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                ForEach(containers) { c in
                    card(c)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            if !containers.isEmpty {
                Text("Váha prázdnej dózy sa pri pridaní jedla odpočíta. Podrž dózu pre úpravu alebo vymazanie.")
                    .font(.footnote)
                    .foregroundStyle(Color.porcieSecondaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    // Keep clear of the home indicator (design nit).
                    .padding(.bottom, 32)
            }
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Dózy")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Pridať dózu", systemImage: "plus") { showNew = true }
            }
        }
        .overlay {
            if containers.isEmpty {
                ContentUnavailableView("Žiadne dózy", systemImage: "takeoutbag.and.cup.and.straw",
                                       description: Text("Odfoť a odváž svoje dózy, aby si ich pri varení len ťukol."))
            }
        }
        .sheet(isPresented: $showNew) {
            ContainerFormView(mode: .new)
        }
        .sheet(item: $editing) { c in
            ContainerFormView(mode: .edit(c))
        }
        .confirmationDialog(deleting.map { "Vymazať „\($0.name)“?" } ?? "",
                            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible,
                            presenting: deleting) { c in
            Button("Vymazať", role: .destructive) {
                do { try DishActions.deleteContainer(c, context: context) } catch { saveFailed = true }
            }
        }
        .onChange(of: router.resetTick) { _, _ in
            showNew = false
            editing = nil
            deleting = nil
        }
        .saveErrorAlert(isPresented: $saveFailed)
    }

    private func card(_ c: FoodContainer) -> some View {
        let active = c.activeDish
        return VStack(alignment: .leading, spacing: 0) {
            Color.clear
                .frame(height: 120)
                .overlay { ContainerPhoto(data: c.photo, symbolFont: .largeTitle) }
                .clipped()
            VStack(alignment: .leading, spacing: 2) {
                Text(c.name)
                    .font(.headline)
                    .lineLimit(2)
                Text(SKFormat.grams(c.tareGrams))
                    .font(.subheadline)
                    .foregroundStyle(Color.porcieSecondaryText)
                if let active {
                    Text(active.name)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .lineLimit(1)
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 22, style: .continuous))
        .contextMenu {
            Button("Upraviť", systemImage: "pencil") { editing = c }
            Section {
                Button("Vymazať", systemImage: "trash", role: .destructive) { deleting = c }
                    .disabled(active != nil)
                if active != nil {
                    Text("Dóza sa práve používa.")
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(c.name), \(SlovakText.gramsSpoken(c.tareGrams))" + (active.map { ", \($0.name)" } ?? ""))
    }
}

/// Screen 9: new / edit container.
struct ContainerFormView: View {
    enum Mode {
        case new
        case edit(FoodContainer)
    }

    private enum Focus: Hashable { case name, tare }

    let mode: Mode
    var onCreated: ((FoodContainer) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @State private var name: String
    @State private var tareText: String
    @State private var photo: Data?
    @State private var pickerItem: PhotosPickerItem?
    @State private var showCamera = false
    @State private var showDiscard = false
    @State private var touched: Set<Focus> = []
    @State private var saveFailed = false
    @FocusState private var focus: Focus?
    private let initialName: String
    private let initialTare: String

    init(mode: Mode, onCreated: ((FoodContainer) -> Void)? = nil) {
        self.mode = mode
        self.onCreated = onCreated
        switch mode {
        case .new:
            _name = State(initialValue: "")
            _tareText = State(initialValue: "")
            _photo = State(initialValue: nil)
            initialName = ""
            initialTare = ""
        case .edit(let c):
            _name = State(initialValue: c.name)
            _tareText = State(initialValue: String(c.tareGrams))
            _photo = State(initialValue: c.photo)
            initialName = c.name
            initialTare = String(c.tareGrams)
        }
    }

    private var isEdit: Bool {
        if case .edit = mode { return true }
        return false
    }

    private var tare: Int? { NumberInput.value(tareText) }
    private var nameError: ContainerValidation.Failure? { ContainerValidation.nameError(name) }
    private var tareError: ContainerValidation.Failure? { ContainerValidation.tareError(tare) }
    private var isValid: Bool { nameError == nil && tareError == nil }
    private var isDirty: Bool {
        if name != initialName || tareText != initialTare { return true }
        if case .edit(let c) = mode { return photo != c.photo }
        return photo != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 12) {
                        ContainerPhoto(data: photo, symbolFont: .largeTitle)
                            .frame(width: 160, height: 120)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .accessibilityHidden(true)
                        HStack(spacing: 10) {
                            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                                Button("Odfotiť", systemImage: "camera") { showCamera = true }
                                    .buttonStyle(.bordered)
                                    .buttonBorderShape(.capsule)
                            }
                            PhotosPicker(selection: $pickerItem, matching: .images) {
                                Label("Z fotiek", systemImage: "photo.on.rectangle")
                            }
                            .buttonStyle(.bordered)
                            .buttonBorderShape(.capsule)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                } footer: {
                    Text("Odfoť dózu zhora, nech ju spoznáš aj v chladničke.")
                }

                Section {
                    TextField("Napr. veľká sklenená", text: $name)
                        .focused($focus, equals: .name)
                        .textInputAutocapitalization(.sentences)
                        .submitLabel(.next)
                        .onSubmit { focus = .tare }
                } header: {
                    Text("Názov")
                } footer: {
                    if touched.contains(.name), let nameError { ErrorText(message: nameError.message) }
                }

                Section {
                    GramsField(placeholder: "0", text: $tareText, focus: $focus, field: Focus.tare,
                               showsError: touched.contains(.tare) && tareError != nil, maxDigits: 4)
                } header: {
                    Text("Váha prázdnej dózy")
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        if touched.contains(.tare), let tareError { ErrorText(message: tareError.message) }
                        Text("Váž s vekom, ak ho necháš na dóze aj pri vážení jedla.")
                    }
                }
            }
            .navigationTitle(isEdit ? "Upraviť dózu" : "Nová dóza")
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
                    Button("Hotovo") { focus = nil }
                }
            }
            .confirmationDialog("Zahodiť zmeny?", isPresented: $showDiscard, titleVisibility: .visible) {
                Button("Zahodiť", role: .destructive) { dismiss() }
                Button("Pokračovať v úpravách", role: .cancel) {}
            }
            .onChange(of: focus) { old, _ in
                if let old { touched.insert(old) }
            }
            .onChange(of: pickerItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let small = ImageDownscaler.jpeg(from: data) {
                        photo = small
                    }
                }
            }
            .fullScreenCover(isPresented: $showCamera) {
                CameraPicker { image in
                    if let small = ImageDownscaler.jpeg(from: image) { photo = small }
                }
                .ignoresSafeArea()
            }
            .task {
                guard !isEdit else { return }
                try? await Task.sleep(for: .milliseconds(500))
                focus = .name
            }
            .saveErrorAlert(isPresented: $saveFailed)
        }
        .interactiveDismissDisabled(isDirty)
    }

    private func save() {
        guard isValid, let tare else { return }
        let cleanName = DishValidation.trimmed(name)
        do {
            switch mode {
            case .new:
                let c = try DishActions.createContainer(name: cleanName, tareGrams: tare, photo: photo, context: context)
                onCreated?(c)
            case .edit(let c):
                try DishActions.updateContainer(c, name: cleanName, tareGrams: tare, photo: photo, context: context)
            }
        } catch {
            saveFailed = true
            return
        }
        dismiss()
    }
}

/// Downscale to max 1024 px and re-encode as JPEG (keeps the store small).
enum ImageDownscaler {
    static func jpeg(from data: Data, maxSide: Int = 1024) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        return jpeg(from: image, maxSide: maxSide)
    }

    static func jpeg(from image: UIImage, maxSide: Int = 1024) -> Data? {
        let pxW = Int(image.size.width * image.scale)
        let pxH = Int(image.size.height * image.scale)
        let target = ImageSizing.fit(width: pxW, height: pxH, maxSide: maxSide)
        guard target.width > 0, target.height > 0 else { return nil }
        let size = CGSize(width: target.width, height: target.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return rendered.jpegData(compressionQuality: 0.8)
    }
}

/// The only UIKit bridge: system camera.
struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    @MainActor
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker

        init(_ parent: CameraPicker) {
            self.parent = parent
        }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                parent.onImage(image)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
