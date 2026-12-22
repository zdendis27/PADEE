//
//  SignInView.swift
//  PADEE
//
//  P0 Vítej: kreslená džungle s logem na kameni přes celou obrazovku,
//  nahoře velký nápis padee (wordmark) a dole skleněný panel (Liquid Glass) s přihlášením.
//  Hlavní cesta je Sign in with Apple; přihlášení kódem z e-mailu je náhradní,
//  dokud není aktivní placený Apple Developer Program.
//

import AuthenticationServices
import SwiftUI

struct SignInView: View {
    /// ViewModel dostáváme zvenku (z ContentView), aby existoval jen jeden.
    let auth: AuthViewModel

    /// Co uživatel píše do textových polí. `@State` = View si to pamatuje.
    @State private var email = ""
    @State private var code = ""
    /// Ukázat pole pro e-mail místo dvou hlavních tlačítek?
    @State private var showsEmailForm = false
    /// Běží zrovna síťový požadavek? Tlačítka se mezitím zablokují.
    @State private var isWorking = false

    var body: some View {
        VStack {
            // Wordmark „padee“ jako vektorový obrázek z Assets (Wordmark.imageset).
            // Je to jedna křivka (ne text), takže vypadá všude stejně bez ohledu
            // na font. V Assets má „template“ = SwiftUI ho přebarví podle
            // `.foregroundStyle`. `.resizable()` + `.scaledToFit()` zachová poměr
            // stran. Výška rámu zahrnuje i nožičku „p“ pod účaří, takže malá
            // písmena (x-výška) zaberou jen asi 59 % výšky. Při 92 bodech mají
            // ~54 bodů, tedy zhruba jako verzálky dřívějšího textu 76 bodů.
            Image("Wordmark")
                .resizable()
                .scaledToFit()
                .frame(height: 92)
                .foregroundStyle(.white)
                .accessibilityLabel("padee")
                .shadow(color: .black.opacity(0.5), radius: 12, y: 2)
                .padding(.top, 30)
                .accessibilityAddTraits(.isHeader)

            Spacer()

            panel
                .padding(.horizontal, 14)
                .padding(.bottom, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { background }
        .disabled(isWorking)
        .animation(.smooth, value: showsEmailForm)
        .animation(.smooth, value: auth.emailWaitingForCode)
    }

    // MARK: - Pozadí

    private var background: some View {
        ZStack(alignment: .top) {
            // Kreslená džungle (design/padee-dzungle-kresba.jpg, poměr 9:16).
            // iPhone je protáhlejší, takže `scaledToFill` musí něco z boků oříznout.
            // Neořezáváme rovnoměrně: 70 % ořezu jde zleva (sklenka tam má
            // z okraje přečnívat) a 30 % zprava, ať je míček vpravo celý.
            GeometryReader { proxy in
                let imageAspect: CGFloat = 1728.0 / 3072.0
                let scaledWidth = max(proxy.size.width, proxy.size.height * imageAspect)
                let overflow = scaledWidth - proxy.size.width
                Image("StartJungle")
                    .resizable()
                    .scaledToFill()
                    .frame(width: scaledWidth, height: proxy.size.height)
                    .offset(x: -overflow * 0.7)
                    .frame(width: proxy.size.width, alignment: .leading)
                    .clipped()
            }
            .accessibilityElement()
            .accessibilityLabel("Kreslené logo padee, martini s padelovým míčkem, na kameni v džungli")

            // Tmavý přechod nahoře, ať je bílý nápis dobře čitelný.
            LinearGradient(
                colors: [Color(hex: 0x0A1A13).opacity(0.72), Color(hex: 0x0A1A13).opacity(0)],
                startPoint: .top, endPoint: .bottom
            )
            .frame(height: 300)
        }
        .ignoresSafeArea()   // i pod hodiny, Dynamic Island a klávesnici
    }

    // MARK: - Skleněný panel

    private var panel: some View {
        VStack(spacing: 8) {
            if let sentTo = auth.emailWaitingForCode {
                codeForm(sentTo: sentTo)
            } else if showsEmailForm {
                emailForm
            } else {
                mainButtons
            }

            if let message = auth.errorMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(14)
        // Liquid Glass z iOS 26: rozmazané a lehce zabarvené sklo.
        .glassEffect(.regular, in: .rect(cornerRadius: 36))
    }

    private var mainButtons: some View {
        VStack(spacing: 8) {
            // Hotové tlačítko od Applu. Vzhled a text řeší systém sám.
            SignInWithAppleButton(.continue) { request in
                auth.prepareAppleRequest(request)
            } onCompletion: { result in
                Task { await auth.handleAppleResult(result) }
            }
            .signInWithAppleButtonStyle(.black)
            .frame(height: 54)
            .clipShape(.capsule)

            Button {
                showsEmailForm = true
            } label: {
                Label("Pokračovat e-mailem", systemImage: "envelope")
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(.white, in: .capsule)
                    .foregroundStyle(PadeeTheme.green)
            }
            .font(.headline)

            Text("Pošleme ti kód na e-mail, bez hesla.")
                .font(.caption)
                .foregroundStyle(Color(hex: 0x3A3A3C))
                .padding(.top, 2)
        }
    }

    private var emailForm: some View {
        VStack(spacing: 8) {
            TextField("E-mail", text: $email)
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.send)
                .onSubmit(sendCode)
                .padeeField()

            PrimaryButton(title: "Poslat kód", disabled: email.isEmpty, action: sendCode)

            Button("Zpět") {
                auth.cancelEmailCode()
                showsEmailForm = false
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(PadeeTheme.green)
            .padding(.top, 2)
        }
    }

    private func codeForm(sentTo: String) -> some View {
        VStack(spacing: 8) {
            Text("Kód jsme poslali na \(sentTo)")
                .font(.footnote)
                .multilineTextAlignment(.center)

            TextField("Kód z e-mailu", text: $code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode) // iOS nabídne kód z Mailu sám
                .multilineTextAlignment(.center)
                .font(.title2.monospaced())
                .padeeField()

            PrimaryButton(title: "Přihlásit se", disabled: code.count < 6) {
                run { await auth.verifyEmailCode(code) }
            }

            Button("Změnit e-mail") {
                code = ""
                auth.cancelEmailCode()
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(PadeeTheme.green)
            .padding(.top, 2)
        }
    }

    private func sendCode() {
        guard !email.isEmpty else { return }
        run { await auth.sendEmailCode(to: email) }
    }

    /// Spustí asynchronní akci a po dobu jejího běhu zablokuje tlačítka.
    private func run(_ action: @escaping () async -> Void) {
        Task {
            isWorking = true
            await action()
            isWorking = false
        }
    }
}

/// Plné zelené tlačítko ve tvaru kapsle.
private struct PrimaryButton: View {
    let title: String
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(PadeeTheme.green.opacity(disabled ? 0.4 : 1), in: .capsule)
                .foregroundStyle(.white)
        }
        .disabled(disabled)
    }
}

private extension View {
    /// Bílé textové pole ve tvaru kapsle.
    func padeeField() -> some View {
        self
            .padding(.horizontal, 20)
            .frame(minHeight: 54)
            .background(.white, in: .capsule)
    }
}

#Preview {
    SignInView(auth: AuthViewModel())
}
