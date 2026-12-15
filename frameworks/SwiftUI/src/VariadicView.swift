import UIKit

public enum _VariadicView {
    public typealias Root = _VariadicView_Root
    public typealias ViewRoot = _VariadicView_ViewRoot
    public typealias Children = _VariadicView_Children
    public typealias UnaryViewRoot = _VariadicView_UnaryViewRoot
    public typealias MultiViewRoot = _VariadicView_MultiViewRoot

    public struct Tree<Root: _VariadicView_Root, Content> {
        public var root: Root
        public var content: Content
        public init(_ root: Root, @ViewBuilder content: () -> Content) {
            self.root = root
            self.content = content()
        }
    }
}

extension _VariadicView.Tree: View, PrimitiveView where Root: _VariadicView_ViewRoot, Content: View {
    public typealias Body = Never
    public var body: Never { neverBody(Self.self) }
    func makeNode(_ env: EnvironmentValues) -> Node { let n = VariadicTreeNode(); n.update(self, env); return n }
}

public protocol _VariadicView_Root {}

public protocol _VariadicView_ViewRoot: _VariadicView_Root {
    associatedtype Body: View
    @ViewBuilder func body(children: _VariadicView_Children) -> Body
}

public protocol _VariadicView_UnaryViewRoot: _VariadicView_ViewRoot {}

public protocol _VariadicView_MultiViewRoot: _VariadicView_ViewRoot {}

public struct _VariadicView_Children: RandomAccessCollection {
    public struct Child: View {
        let view: any View
        public var body: some View { AnyView(view) }
    }
    let views: [any View]
    public var startIndex: Int { 0 }
    public var endIndex: Int { views.count }
    public subscript(position: Int) -> Child { Child(view: views[position]) }
}

protocol VariadicTreeLike {
    func renderedRoot() -> any View
}

extension _VariadicView.Tree: VariadicTreeLike where Root: _VariadicView_ViewRoot, Content: View {
    func renderedRoot() -> any View {
        let views = (content as? GroupView)?.childViews ?? [content]
        return AnyView(root.body(children: _VariadicView_Children(views: views)))
    }
}

final class VariadicTreeNode: ContainerNode {
    override func update(_ view: any View, _ env: EnvironmentValues) {
        super.update(view, env)
        guard let tree = view as? VariadicTreeLike else { return }
        content = adopt(reconcile(content, tree.renderedRoot(), env))
    }
}
