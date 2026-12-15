import SwiftUI

enum Screens {
    static let names = ["buttonStyle", "primitiveButtonStyle", "toggleStyle", "textFieldStyle", "labelStyle",
                        "progressViewStyle", "toolbar", "listRow", "image", "scrollView"]

    @ViewBuilder
    static func view(named name: String) -> some View {
        switch name {
        case "buttonStyle":
            VStack(spacing: 24) {
                Button("Go") {}.buttonStyle(PrimaryButtonStyle())
                Button("Disabled") {}.buttonStyle(PrimaryButtonStyle()).disabled(true)
            }
        case "primitiveButtonStyle":
            Button(action: {}) { Text("Trigger") }.buttonStyle(TriggerButtonStyle())
        case "toggleStyle":
            Toggle("Option", isOn: .constant(true)).toggleStyle(BoxToggleStyle()).padding()
        case "textFieldStyle":
            VStack(spacing: 24) {
                TextField("Name", text: .constant("Alice")).textFieldStyle(BoxFieldStyle())
                TextField("Name", text: .constant("")).textFieldStyle(.roundedBorder)
            }
            .padding()
        case "labelStyle":
            Label("Title", systemImage: "star").labelStyle(ChipLabelStyle())
        case "progressViewStyle":
            VStack(spacing: 24) {
                ProgressView(value: 0.5).progressViewStyle(BarProgressStyle()).frame(height: 20)
                ProgressView(value: 0.5).progressViewStyle(.linear)
            }
            .padding()
        case "toolbar":
            NavigationStack {
                Text("Body")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .toolbarBackground(Color.red, for: .navigationBar)
                    .toolbarBackground(.visible, for: .navigationBar)
                    .toolbar { ToolbarItem(placement: .bottomBar) { Text("bottom") } }
                    .navigationTitle("Title")
            }
        case "listRow":
            List {
                Text("Row").listRowBackground(Color.red).listRowSeparator(.hidden)
                Text("Row 2")
            }
            .scrollContentBackground(.hidden)
            .background(Color.yellow)
        case "image":
            Image("panel")
                .resizable(capInsets: EdgeInsets(top: 16, leading: 16, bottom: 16, trailing: 16), resizingMode: .stretch)
                .frame(width: 240, height: 160)
        case "scrollView":
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 8) {
                    ForEach(0..<20) { index in
                        Text("Item \(index)")
                    }
                }
                .padding()
            }
        default:
            Text("unknown screen \(name)")
        }
    }
}
