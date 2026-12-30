import AuthenticationServices
import SwiftUI

/// Signing in to an FPL Toolkit account, or making one: Apple, Google, or email and password. Only
/// what the server offers is shown. Always optional; the app works without it.
struct SignInView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.webAuthenticationSession) private var webSession
    @Environment(\.colorScheme) private var colorScheme
    /// Signed in, and any choice of team made. Runs after the sheet has closed.
    var onSignedIn: () -> Void = {}

    enum Step: Equatable {
        case start
        case email
        case newAccount
        case forgotten
        /// A new Apple ID: is there an account to connect it to?
        case choose(Account.Answer.Choice)
        case team(Account.Answer.TeamChoice)
        /// Something to read, such as "Check your email".
        case message(String)
    }

    @State private var step = Step.start
    @State private var email = ""
    @State private var password = ""
    @State private var busy = false
    @State private var problem: String?
    /// The value behind the fingerprint Apple was given, kept while its window is open.
    @State private var appleNonce = ""
    /// A new Apple ID waiting to be connected, or to become a new account.
    @State private var apple: Account.AppleProof?
    /// The FPL team to follow here once the sheet has closed.
    @State private var team: Int?
    @State private var done = false
    @AccessibilityFocusState private var problemFocused: Bool

    private var google: Bootstrap.Config.SignIn.Google? { appModel.signInOptions?.google }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: ToolkitSpace.lg) {
                    content
                    if let problem {
                        Text(problem)
                            .font(.callout)
                            .foregroundStyle(ToolkitColor.error)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityFocused($problemFocused)
                    }
                }
                .padding(ToolkitSpace.page)
                .frame(maxWidth: .infinity, alignment: .leading)
                .disabled(busy)
            }
            .scrollDismissesKeyboard(.interactively)
            .toolkitScreen()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if canGoBack {
                        Button("Back") { go(.start) }.disabled(busy)
                    } else {
                        Button("Close") { dismiss() }
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    if busy { ProgressView().accessibilityLabel("Signing in") }
                }
            }
        }
        .interactiveDismissDisabled(busy)
        .onDisappear(perform: finish)
    }

    private var title: String {
        switch step {
        case .start: apple == nil ? "Sign in" : "Connect your account"
        case .email: "Sign in with email"
        case .newAccount: "Create account"
        case .forgotten: "Forgotten password"
        case .choose: "Sign in"
        case .team: "Your FPL team"
        case .message: "Nearly there"
        }
    }

    private var canGoBack: Bool {
        switch step {
        case .email, .newAccount, .forgotten: true
        default: false
        }
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .start: start
        case .email: emailForm
        case .newAccount: newAccountForm
        case .forgotten: forgottenForm
        case .choose(let choice): choose(choice)
        case .team(let choice): chooseTeam(choice)
        case .message(let text): message(text)
        }
    }

    // MARK: Steps

    @ViewBuilder
    private var start: some View {
        note(apple == nil
             ? "Use the same account as on fpltoolkit.co.uk, and your plans and leagues are in both places. New here? This makes your account."
             : "Sign in the way you do on fpltoolkit.co.uk. We'll add your Apple ID, so you can use either next time.")
        VStack(spacing: ToolkitSpace.md) {
            if apple == nil {
                SignInWithAppleButton(.continue) { request in
                    appleNonce = OneTimeSecret.make()
                    request.requestedScopes = [.fullName, .email]
                    request.nonce = OneTimeSecret.hex(appleNonce)
                } onCompletion: { result in
                    Task { await finishApple(result) }
                }
                // White disappears into the light screen. The button keeps its first style, hence the id.
                .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                .id(colorScheme)
                .frame(height: 52)
                .clipShape(RoundedRectangle(cornerRadius: ToolkitRadius.button))
            }
            if let google {
                Button("Continue with Google") { Task { await useGoogle(google.clientId) } }
                    .buttonStyle(ToolkitSecondaryButtonStyle())
            }
            Button("Continue with email") { go(.email) }
                .buttonStyle(ToolkitSecondaryButtonStyle())
        }
        if let privacy = appModel.webURL("app/privacy") {
            Link(destination: privacy) {
                Text("How we use your details")
                    .font(.footnote)
                    .multilineTextAlignment(.leading)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
        }
    }

    @ViewBuilder
    private var emailForm: some View {
        emailField
        passwordField(new: false)
        Button("Sign in") {
            Task { await send(.password(email: email.trimmed, password: password)) }
        }
        .buttonStyle(ToolkitPrimaryButtonStyle())
        .disabled(email.trimmed.isEmpty || password.isEmpty)
        VStack(alignment: .leading, spacing: 0) {
            textButton("Forgotten password?") { go(.forgotten) }
            if apple == nil { textButton("Create an account") { go(.newAccount) } }
        }
    }

    @ViewBuilder
    private var newAccountForm: some View {
        emailField
        passwordField(new: true)
        Button("Create account") {
            Task { await run { try await appModel.account.signUp(email: email.trimmed, password: password) } }
        }
        .buttonStyle(ToolkitPrimaryButtonStyle())
        .disabled(email.trimmed.isEmpty || password.isEmpty)
        textButton("I already have an account") { go(.email) }
    }

    @ViewBuilder
    private var forgottenForm: some View {
        note("We'll email you a link to choose a new password on our website. Then come back and sign in.")
        emailField
        Button("Email me a link") {
            Task {
                await attempt {
                    let notice = try await appModel.account.repository.sendPasswordLink(to: email.trimmed)
                    password = ""
                    go(.message(notice))
                }
            }
        }
        .buttonStyle(ToolkitPrimaryButtonStyle())
        .disabled(email.trimmed.isEmpty)
    }

    @ViewBuilder
    private func choose(_ choice: Account.Answer.Choice) -> some View {
        heading(choice.title)
        note(choice.message)
        Button("Connect my account") { go(.start) }
            .buttonStyle(ToolkitPrimaryButtonStyle())
        Button("I'm new, create an account") {
            guard let apple else { return }
            Task { await send(.apple(apple, confirmNew: true)) }
        }
        .buttonStyle(ToolkitSecondaryButtonStyle())
    }

    @ViewBuilder
    private func chooseTeam(_ choice: Account.Answer.TeamChoice) -> some View {
        heading("Which FPL team is yours?")
        note("Your account and this iPhone follow different teams. We'll use your choice in both.")
        Button("Team \(String(choice.device)), on this iPhone") {
            Task {
                await attempt {
                    try await appModel.account.saveTeam(choice.device)
                    close()
                }
            }
        }
        .buttonStyle(ToolkitSecondaryButtonStyle())
        Button("Team \(String(choice.account)), on my account") {
            team = choice.account
            close()
        }
        .buttonStyle(ToolkitSecondaryButtonStyle())
    }

    @ViewBuilder
    private func message(_ text: String) -> some View {
        note(text)
        if appModel.account.isSignedIn {
            Button("Continue") { close() }
                .buttonStyle(ToolkitPrimaryButtonStyle())
        } else {
            Button("Sign in") { go(.email) }
                .buttonStyle(ToolkitPrimaryButtonStyle())
        }
    }

    // MARK: Pieces

    private func heading(_ text: String) -> some View {
        Text(text)
            .font(.title2.weight(.bold))
            .foregroundStyle(ToolkitColor.primaryText)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(ToolkitColor.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func textButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.callout)
                .foregroundStyle(ToolkitColor.link)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var emailField: some View {
        field("Email") {
            TextField("", text: $email)
                .textContentType(.username)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
    }

    private func passwordField(new: Bool) -> some View {
        field("Password") {
            SecureField("", text: $password)
                .textContentType(new ? .newPassword : .password)
        }
    }

    private func field(_ label: String, @ViewBuilder input: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(ToolkitColor.primaryText)
                .accessibilityHidden(true)
            input()
                .font(.body)
                .foregroundStyle(ToolkitColor.primaryText)
                .padding(.horizontal, ToolkitSpace.md)
                .padding(.vertical, ToolkitSpace.sm)
                .frame(minHeight: 48)
                .background(ToolkitColor.raised, in: RoundedRectangle(cornerRadius: ToolkitRadius.pill))
                .overlay(RoundedRectangle(cornerRadius: ToolkitRadius.pill).strokeBorder(ToolkitColor.border))
                .accessibilityLabel(label)
        }
    }

    // MARK: Doing it

    private func go(_ next: Step) {
        problem = nil
        step = next
    }

    private func close() {
        done = true
        dismiss()
    }

    /// After the sheet has gone, so the screens underneath change once and nothing is torn down with
    /// it open. Swiping away once signed in counts too.
    private func finish() {
        let chosen = team, signedIn = done || appModel.account.isSignedIn
        Task {
            await appModel.account.refreshIfNeeded()
            if let chosen { appModel.follow(entryId: chosen) }
            if signedIn { onSignedIn() }
        }
    }

    private func useGoogle(_ clientId: String) async {
        await attempt {
            let trip = GoogleSignIn(clientId: clientId)
            let answer = try await webSession.authenticate(using: trip.url, callbackURLScheme: trip.scheme)
            guard let proof = trip.proof(from: answer) else {
                show("Google didn't finish signing you in. Try again.")
                return
            }
            handle(try await appModel.account.signIn(proof, connecting: apple))
        }
    }

    private func finishApple(_ result: Result<ASAuthorization, any Error>) async {
        await attempt {
            guard let credential = try result.get().credential as? ASAuthorizationAppleIDCredential,
                  let token = credential.identityToken.flatMap({ String(data: $0, encoding: .utf8) }) else {
                show("Apple didn't finish signing you in. Try again.")
                return
            }
            let name = credential.fullName.map { PersonNameComponentsFormatter().string(from: $0) }
            let proof = Account.AppleProof(
                idToken: token, nonce: appleNonce,
                code: credential.authorizationCode.flatMap { String(data: $0, encoding: .utf8) },
                name: name?.isEmpty == false ? name : nil)
            let answer = try await appModel.account.signIn(.apple(proof, confirmNew: false), connecting: nil)
            if answer.status == .chooseAccount { apple = proof }
            handle(answer)
        }
    }

    private func send(_ proof: Account.Proof) async {
        // Making the Apple ID its own account isn't also connecting it to another.
        let joining: Account.AppleProof? = if case .apple = proof { nil } else { apple }
        await run { try await appModel.account.signIn(proof, connecting: joining) }
    }

    private func run(_ call: () async throws -> Account.Answer) async {
        await attempt { handle(try await call()) }
    }

    private func handle(_ answer: Account.Answer) {
        switch answer.status {
        case .signedIn:
            password = ""
            if let choice = answer.teamChoice {
                go(.team(choice))
            } else {
                // Nothing followed on this iPhone yet: the account's team saves typing it in.
                if appModel.entryId == nil { team = answer.account?.entryId }
                if let notice = answer.notice { go(.message(notice)) } else { close() }
            }
        case .chooseAccount:
            go(.choose(answer.choice ?? .init(title: "Already use FPL Toolkit?", message: "Connect your account, or create a new one.")))
        case .checkEmail:
            go(.message(answer.notice ?? "Check your email, then come back and sign in."))
        case .unknown:
            show("Update the app to sign in this way.")
        }
    }

    private func attempt(_ work: () async throws -> Void) async {
        problem = nil
        busy = true
        defer { busy = false }
        do {
            try await work()
        } catch let error as APIError {
            show(ErrorCopy(signingIn: error).message)
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            // They closed Google's page.
        } catch let error as ASAuthorizationError where error.code == .canceled {
            // They closed Apple's sheet.
        } catch is CancellationError {
        } catch {
            show("That didn't finish. Try again.")
        }
    }

    private func show(_ text: String) {
        problem = text
        problemFocused = true
    }
}

#Preview {
    SignInView()
        .environment(AppModel())
}
