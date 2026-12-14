import Foundation
import Observation
import SwiftUI
import os

enum Route: Hashable {
    case detail(Int)
}

@Observable
@MainActor
final class SettingsModel {
    var name = "Name"
    var photo: URL?
    var loadError: String?
    var failure: String?
    var path: [Route] = []
    var ticks = 0
    private let log = os.Logger(subsystem: "space.kern0x1b.probe", category: "settings")

    func load() async {
        do {
            try await Task.sleep(for: .milliseconds(10))
            name = String(format: "%@ %d", "user", 1)
            photo = URL(filePath: "/tmp/photo.jpg")
            let title = String(localized: "Settings")
            name = title + (Bundle.main.infoDictionary?["CFBundleName"] as? String ?? "")
        } catch {
            loadError = error.localizedDescription
            log.error("load failed \(error.localizedDescription, privacy: .public)")
        }
    }

    func watch() async {
        let stream = AsyncStream<Int> { continuation in
            continuation.yield(1)
            continuation.finish()
        }
        for await value in stream {
            ticks += value
        }
    }

    func start() {
        Task {
            await load()
        }
    }
}

struct SettingsRow: View {
    let title: String
    var body: some View {
        HStack {
            Text(verbatim: title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
            Spacer()
            Image(systemName: "checkmark")
        }
        .padding(.leading, 4)
        .padding(4)
        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
        .listRowBackground(Color.white)
        .listRowSeparator(.hidden)
    }
}

struct SettingsView: View {
    @State private var model = SettingsModel()
    @State private var logOutConfirm = false
    @State private var showFailure = false
    @Environment(\.editMode) private var editMode

    @ViewBuilder
    var accountRows: some View {
        NavigationLink(value: Route.detail(1)) {
            Text(LocalizedStringKey("Account"))
        }
        Button(role: .destructive) {
            logOutConfirm = true
        } label: {
            Text("Log Out")
        }
        Image("checkmark", bundle: .module)
            .resizable()
            .scaledToFill()
            .frame(width: 60, height: 60)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .opacity(0.5)
    }

    var body: some View {
        NavigationStack(path: $model.path) {
            Group {
                if let error = model.loadError {
                    ContentUnavailableView(label: {
                        Label("Could not load", systemImage: "exclamationmark.triangle")
                    }, description: {
                        Text(error)
                    }, actions: {
                        Button("Retry") {
                            model.start()
                        }
                    })
                } else {
                    List {
                        Section(footer: Text("Footer")) {
                            accountRows
                        }
                        SettingsRow(title: "row")
                        if editMode?.wrappedValue.isEditing == true {
                            Text("Editing")
                        }
                        AsyncImage(url: model.photo) { image in
                            image.resizable()
                        } placeholder: {
                            ZStack {
                                Color.gray
                                RoundedRectangle(cornerRadius: 4)
                                    .shadow(color: .black, radius: 1, x: 0, y: 1)
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                }
            }
            .background {
                Image("SettingsBackground", bundle: .module)
                    .resizable(resizingMode: .tile)
                    .ignoresSafeArea()
            }
            .navigationTitle("Settings")
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .detail(let id):
                    Text("Detail \(id)")
                }
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    EditButton()
                }
            }
            .confirmationDialog("Log Out", isPresented: $logOutConfirm, titleVisibility: .visible) {
                Button("Log Out", role: .destructive) {}
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Are you sure?")
            }
            .alert("Failed", isPresented: $showFailure) {
                Button("OK") {}
            } message: {
                Text("Could not log out")
            }
            .task {
                await model.load()
            }
        }
        .padding(.vertical, 2)
        .opacity(1)
        .font(.body)
    }
}

struct VStackExample: View {
    var body: some View {
        VStack(alignment: .leading) {
            ZStack(alignment: .topLeading) {
                Text(verbatim: "a")
            }
            Spacer()
        }
        Group {
            Text("b")
        }
    }
}

#Preview {
    SettingsView()
}
extension Bundle {
    static var module: Bundle { .main }
}
