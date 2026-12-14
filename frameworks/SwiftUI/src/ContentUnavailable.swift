import UIKit

public struct ContentUnavailableView<Label: View, Description: View, Actions: View>: View, PrimitiveView, GroupView {
    public typealias Body = Never
    public var body: Never { neverBody(Self.self) }
    let label: Label
    let description: Description
    let actions: Actions
    public init(@ViewBuilder label: () -> Label, @ViewBuilder description: () -> Description = { EmptyView() }, @ViewBuilder actions: () -> Actions = { EmptyView() }) {
        self.label = label(); self.description = description(); self.actions = actions()
    }
    var childViews: [any View] {
        [VStack(spacing: 12) {
            label
            description.font(.footnote).foregroundColor(.gray)
            actions
        }]
    }
}
