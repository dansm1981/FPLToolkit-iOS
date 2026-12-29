import SwiftUI

/// Settings' account rows: sign in, or who you are, sign out and delete. Hidden while the server
/// offers no sign-in, unless this iPhone is already signed in.
struct AccountSection: View {
    @Environment(AppModel.self) private var appModel
    /// Shown by Settings itself: this section changes as soon as you're signed in.
    @Binding var signingIn: Bool
    /// What Settings should say once an account is deleted.
    let onDeleted: (String) -> Void
    @State private var confirmingSignOut = false
    @State private var confirmingDelete = false
    @State private var working = false
    @State private var problem: String?

    var body: some View {
        if let account = appModel.account.details {
            Section {
                VStack(alignment: .leading, spacing: ToolkitSpace.xs) {
                    Text(account.label)
                        .foregroundStyle(ToolkitColor.primaryText)
                    if !account.methods.isEmpty {
                        Text("Signs in with \(account.methods.formatted(.list(type: .and)))")
                            .font(.footnote)
                            .foregroundStyle(ToolkitColor.secondaryText)
                    }
                }
                .accessibilityElement(children: .combine)
                Button("Sign out") { confirmingSignOut = true }
                    .disabled(working)
                Button("Delete account", role: .destructive) { confirmingDelete = true }
                    .disabled(working)
            } header: {
                Text("Account")
            } footer: {
                if let problem { Text(problem) }
            }
            .listRowBackground(ToolkitColor.surface)
            .confirmationDialog("Sign out?", isPresented: $confirmingSignOut, titleVisibility: .visible) {
                Button("Sign out") { run { try await appModel.account.signOut() } }
            } message: {
                Text("Your plans and leagues stay in your account. Your watch list, alerts and FPL team stay on this iPhone.")
            }
            .alert("Delete your account?", isPresented: $confirmingDelete) {
                Button("Delete account", role: .destructive) {
                    run { onDeleted(try await appModel.account.delete() ?? "Your account is deleted.") }
                }
                Button("Keep account", role: .cancel) {}
            } message: {
                Text(account.deleteWarning)
            }
        } else if appModel.signInOptions != nil {
            Section {
                Button("Sign in or create an account") { signingIn = true }
            } header: {
                Text("Account")
            } footer: {
                Text("Optional. Your plans and leagues are then the same here and on fpltoolkit.co.uk.")
            }
            .listRowBackground(ToolkitColor.surface)
        }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        Task {
            working = true
            problem = nil
            defer { working = false }
            do {
                try await work()
            } catch let error as APIError {
                problem = ErrorCopy(signingIn: error).message
            } catch {}
        }
    }
}
