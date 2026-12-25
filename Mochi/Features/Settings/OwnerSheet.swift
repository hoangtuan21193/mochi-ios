import SwiftUI

// MARK: - Owner

struct OwnerEditorView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    let owner: Owner

    @State private var name = ""
    @State private var refusal: String?
    @State private var confirmingDelete = false
    @State private var baseline = FormBaseline()

    var body: some View {
        SheetScaffold(title: "Edit owner", isDirty: baseline.isDirty([name])) {
            FormField("Name", text: $name)
            let taken = store.isOwnerNameTaken(name, except: owner.id)
            if taken {
                HelpText("There is already an owner called \(name.trimmingCharacters(in: .whitespaces)).", tone: .warning)
            }
            PrimaryButton(title: "Save") {
                var copy = owner; copy.name = name
                guard store.updateOwner(copy) else { return }
                dismiss()
            }
            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || taken)
            if owner.id != "me" {
                DeleteButton(title: "Delete owner") {
                    if let why = store.ownerDeleteRefusal(owner) { refusal = why } else { confirmingDelete = true }
                }
                .padding(.top, 4)
            } else {
                HelpText("Me can’t be deleted: it is how Mochi tells your own cards and bills from the ones you pay for others.")
            }
            if let refusal {
                Text(verbatim: refusal).font(Organic.value).foregroundStyle(Organic.a800)
            }
        }
        .onAppear { name = owner.name; baseline.mark([name]) }
        .shortSheet()
        .alert("Delete \(owner.name)?", isPresented: $confirmingDelete) {
            Button("Delete", role: .destructive) {
                if let why = store.deleteOwner(owner) { refusal = why } else { dismiss() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("They hold no account or card, so nothing else changes. This cannot be undone.")
        }
    }
}
