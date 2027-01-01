import SwiftUI
import Security

/// Import or refresh the signing certificate from the main Settings page.
struct ZNCertificateSettings: View {
    static var isVisible = false

    @EnvironmentObject private var sharedModel: SharedModel
    @State private var hasCertificate = LCSharedUtils.certificatePassword() != nil
    @State private var status = ""
    @State private var showingImporter = false
    @State private var pickedData: Data?
    @State private var password = ""
    @State private var askingPassword = false

    private var store: Store { LCUtils.store() }

    var body: some View {
        Form {
            Section {
                Label(hasCertificate ? "Certificate is installed" : "No certificate yet",
                      systemImage: hasCertificate ? "checkmark.seal.fill" : "seal")
                if let date = LCUtils.appGroupUserDefault.object(forKey: "LCCertificateUpdateDate") as? Date {
                    Text("Updated: " + date.formatted(date: .abbreviated, time: .shortened)).font(.footnote).foregroundStyle(.secondary)
                }
            }
            Section {
                Button("Import Certificate (.p12)", systemImage: "square.and.arrow.down") { showingImporter = true }
                if store == .SideStore || store == .AltStore {
                    Button("Refresh Certificate from \(LCUtils.getStoreName())", systemImage: "arrow.clockwise") { refreshFromStore() }
                }
                if !status.isEmpty { Text(status).font(.footnote).textSelection(.enabled) }
            } footer: {
                Text("The certificate and its password stay on this device.")
            }
        }
        .navigationTitle("Certificate")
        .betterFileImporter(isPresented: $showingImporter, types: [.p12], multiple: false, callback: { urls in
            showingImporter = false
            guard let url = urls.first, let data = try? Data(contentsOf: url) else { status = "Could not read the file."; return }
            pickedData = data
            password = ""
            // Let the file picker close before showing the password prompt.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { askingPassword = true }
        }, onDismiss: { showingImporter = false })
        .sheet(isPresented: $askingPassword) {
            NavigationView {
                Form { SecureField("Certificate password", text: $password) }
                    .navigationTitle("Password")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { askingPassword = false; pickedData = nil } }
                        ToolbarItem(placement: .confirmationAction) { Button("Import") { askingPassword = false; importPicked() } }
                    }
            }
        }
        .onAppear { Self.isVisible = true; hasCertificate = LCSharedUtils.certificatePassword() != nil; handle(sharedModel.deepLink) }
        .onDisappear { Self.isVisible = false }
        .onChange(of: sharedModel.deepLink) { handle($0) }
    }

    private func importPicked() {
        guard let data = pickedData else { return }
        pickedData = nil
        guard LCUtils.getCertTeamId(withKeyData: data, password: password) != nil else {
            status = "Wrong password or not a valid certificate."
            return
        }
        save(data, password: password)
        UserDefaults.standard.set(LCSharedUtils.appGroupID(), forKey: "LCAppGroupID")
    }

    private func save(_ data: Data, password: String) {
        do {
            try LCSharedUtils.strataStoreSigningIdentity(data, password: password)
            for defaults in [LCUtils.appGroupUserDefault, UserDefaults.standard] {
                defaults.removeObject(forKey: "LCCertificateData")
                defaults.removeObject(forKey: "LCCertificatePassword")
            }
            LCUtils.appGroupUserDefault.set(Date(), forKey: "LCCertificateUpdateDate")
            hasCertificate = true
            status = "Certificate saved."
        } catch { status = error.localizedDescription }
    }

    private func keychainValue(_ account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
            kSecAttrService as String: "com.kdt.livecontainer",
            kSecAttrSynchronizable as String: kSecAttrSynchronizableAny
        ]
        var item: CFTypeRef?
        return SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess ? item as? Data : nil
    }

    private func refreshFromStore() {
        // The built-in SideStore keeps the certificate in the shared keychain.
        if UserDefaults.sideStoreExist() {
            guard let data = keychainValue("signingCertificate") else {
                status = "No certificate found. Sign in to the built-in SideStore first."
                return
            }
            let password = keychainValue("signingCertificatePassword").flatMap { String(data: $0, encoding: .utf8) } ?? ""
            save(data, password: password)
            return
        }
        let scheme = store == .AltStore ? "altstore-classic" : "sidestore"
        guard let url = URL(string: "\(scheme)://certificate?callback_template=livecontainer%3A%2F%2Fcertificate%3Fcert%3D%24%28BASE64_CERT%29%26password%3D%24%28PASSWORD%29") else { return }
        status = "Waiting for \(LCUtils.getStoreName())…"
        UIApplication.shared.open(url)
    }

    private func handle(_ url: URL?) {
        guard let url, url.host == "certificate",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return }
        sharedModel.deepLink = nil
        let values = items.reduce(into: [String: String]()) { $0[$1.name.lowercased()] = $1.value }
        guard let encoded = values["cert"]?.removingPercentEncoding, let password = values["password"],
              let data = Data(base64Encoded: encoded) else { status = "The reply did not contain a certificate."; return }
        save(data, password: password)
    }
}
