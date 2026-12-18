import AuthenticationServices
import CryptoKit
import SwiftUI

struct AuthView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @State private var email = ""
    @State private var password = ""
    @State private var creating = false
    @State private var busy = false
    @State private var error: String?
    @State private var nonce = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Wordmark(height: 72).padding(.top, 8)
                    Text("Welcome").font(Theme.display(40, relativeTo: .largeTitle)).foregroundStyle(Theme.text).padding(.top, 8)
                    Text("Track every drama, rate what you watch and join the community.")
                        .font(Theme.reading(18)).foregroundStyle(Theme.textMuted).fixedSize(horizontal: false, vertical: true)

                    SignInWithAppleButton(.signIn) { request in
                        nonce = Self.randomNonce()
                        request.requestedScopes = [.email]
                        request.nonce = Self.sha256(nonce)
                    } onCompletion: { result in
                        Task { await handleApple(result) }
                    }
                    .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                    .frame(height: 50)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                    HStack { line; Text("or").font(.caption).foregroundStyle(Theme.textDim); line }

                    VStack(spacing: 10) {
                        TextField("Email", text: $email)
                            .keyboardType(.emailAddress).textContentType(.emailAddress)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                        SecureField("Password (6+ characters)", text: $password)
                            .textContentType(creating ? .newPassword : .password)
                    }
                    .textFieldStyle(.plain)
                    .padding(14)
                    .card(14)

                    if let error { ErrorBanner(message: error) }

                    Button { Task { await emailAuth() } } label: {
                        if busy { ProgressView().tint(Theme.onAccent) } else { Text(creating ? "Create Account" : "Sign In") }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(busy || email.isEmpty || password.count < 6)

                    Button(creating ? "Have an account? Sign in" : "New here? Create an account") { creating.toggle() }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.accent)

                    if model.isDemoBackend {
                        Text("Demo mode: accounts are stored on this iPhone only until the KDramaVerse server is connected.")
                            .font(.caption).foregroundStyle(Theme.accent).multilineTextAlignment(.leading)
                    }
                    Text("By continuing you agree to the Terms of Use and Privacy Policy.")
                        .font(.caption2).foregroundStyle(Theme.textDim).multilineTextAlignment(.center)
                    HStack(spacing: 16) {
                        NavigationLink("Terms of Use") { LegalDocView(doc: .terms) }
                        NavigationLink("Privacy Policy") { LegalDocView(doc: .privacy) }
                    }
                    .font(.caption.weight(.semibold)).foregroundStyle(Theme.roseSoft)
                }
                .padding(24)
            }
            .screenBackground()
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Not now") { dismiss() } } }
        }
        .accessibilityIdentifier("authScreen")
    }

    private var line: some View { Rectangle().fill(Theme.stroke).frame(height: 1) }

    private func handleApple(_ result: Result<ASAuthorization, any Error>) async {
        error = nil
        switch result {
        case .success(let auth):
            guard let cred = auth.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = cred.identityToken, let token = String(data: tokenData, encoding: .utf8) else {
                error = "Sign in with Apple didn't return a token."; return
            }
            await finish { try await model.backend.signInWithApple(idToken: token, nonce: nonce) }
        case .failure(let e):
            if (e as? ASAuthorizationError)?.code != .canceled { error = e.localizedDescription }
        }
    }

    private func emailAuth() async {
        error = nil
        let e = email.trimmingCharacters(in: .whitespaces)
        await finish { creating ? try await model.backend.signUp(email: e, password: password) : try await model.backend.signIn(email: e, password: password) }
    }

    private func finish(_ work: () async throws -> UUID) async {
        busy = true; defer { busy = false }
        do {
            let id = try await work()
            await model.didSignIn(id)
            dismiss()
        } catch { self.error = error.localizedDescription }
    }

    static func randomNonce(length: Int = 32) -> String {
        let chars = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var rng = SystemRandomNumberGenerator()
        return String((0..<length).map { _ in chars[Int(rng.next() % UInt64(chars.count))] })
    }

    static func sha256(_ input: String) -> String {
        SHA256.hash(data: Data(input.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
