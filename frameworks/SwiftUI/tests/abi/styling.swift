import SwiftUI

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.blue))
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct TriggerButtonStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.onTapGesture { configuration.trigger() }
    }
}

struct BoxToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Spacer()
            Image(systemName: configuration.isOn ? "checkmark.square" : "square")
        }
        .onTapGesture { configuration.isOn.toggle() }
    }
}

struct ChipLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.icon
            configuration.title
        }
    }
}

struct BarProgressStyle: ProgressViewStyle {
    func makeBody(configuration: Configuration) -> some View {
        GeometryReader { proxy in
            RoundedRectangle(cornerRadius: 2)
                .frame(width: proxy.size.width * (configuration.fractionCompleted ?? 0))
        }
    }
}

struct BoxFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .padding(6)
            .background(RoundedRectangle(cornerRadius: 4).stroke(Color.gray))
    }
}

struct StylingProbe: View {
    @State var on = false
    @State var text = ""
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                ForEach(0..<20) { index in
                    Text(String(index))
                }
            }
        }
        .toolbarBackground(Color.red, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .bottomBar) { Text("bottom") }
        }
        .scrollContentBackground(.hidden)
        Button("Go") {}.buttonStyle(PrimaryButtonStyle())
        Button(action: {}) { Text("Trigger") }.buttonStyle(TriggerButtonStyle())
        Toggle("Option", isOn: $on).toggleStyle(BoxToggleStyle())
        Label("Title", systemImage: "star").labelStyle(ChipLabelStyle())
        ProgressView(value: 0.5).progressViewStyle(BarProgressStyle())
        ProgressView(value: 0.5).progressViewStyle(.linear)
        TextField("Name", text: $text).textFieldStyle(BoxFieldStyle())
        TextField("Name", text: $text).textFieldStyle(.roundedBorder)
        List {
            Text("Row").listRowBackground(Color.red).listRowSeparator(.hidden)
        }
        Image("panel").resizable(capInsets: EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4), resizingMode: .stretch)
    }
}
