import ScriptCore
import SwiftUI

extension View {
    /// Asks before deleting `take` once `pending` holds it. Attach it to the button that asked, so the
    /// dialog opens from there; Photos keeps its own copy, so the message says whether one exists.
    func deleteTakeDialog(_ take: Take, pending: Binding<Take?>, onDelete: @escaping (Take) -> Void) -> some View {
        let isPresented = Binding(get: { pending.wrappedValue?.id == take.id },
                                  set: { if !$0 { pending.wrappedValue = nil } })
        return confirmationDialog("Delete this take?", isPresented: isPresented, titleVisibility: .visible) {
            Button("Delete Take", role: .destructive) { onDelete(take) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(take.savedToPhotos ? "The copy in Photos stays." : "This take isn't in Photos yet. It can't be recovered.")
        }
    }
}
