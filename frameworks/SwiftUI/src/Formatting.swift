import UIKit
import CoreGraphics

extension Text {
    public enum DateStyle {
        case time, date, relative, offset, timer

        func string(for date: Date) -> String {
            let formatter = DateFormatter()
            switch self {
            case .time:
                formatter.timeStyle = .short
                formatter.dateStyle = .none
            case .date:
                formatter.dateStyle = .medium
                formatter.timeStyle = .none
            case .relative, .offset, .timer:
                let seconds = Int(abs(date.timeIntervalSinceNow))
                let minutes = seconds / 60
                if minutes < 60 { return "\(minutes) min" }
                return "\(minutes / 60) hr"
            }
            return formatter.string(from: date)
        }
    }

    public init(_ date: Date, style: DateStyle) {
        self.init(verbatim: style.string(for: date))
    }

    public init(_ dates: ClosedRange<Date>) {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        self.init(verbatim: formatter.string(from: dates.lowerBound) + " – " + formatter.string(from: dates.upperBound))
    }
}

public struct AsyncImage<Content: View>: View, PrimitiveView {
    public typealias Body = Never
    public var body: Never { neverBody(Self.self) }
    let url: URL?
    let scale: CGFloat
    let transaction: Transaction
    let makeContent: ((AsyncImagePhase) -> Content)?
    public init(url: URL?, scale: CGFloat = 1, transaction: Transaction = Transaction(), @ViewBuilder content: @escaping (AsyncImagePhase) -> Content) {
        self.url = url; self.scale = scale; self.transaction = transaction; self.makeContent = content
    }
    func makeNode(_ env: EnvironmentValues) -> Node { let n = AsyncImageNode(); n.update(self, env); return n }
}

public enum AsyncImagePhase {
    case empty
    case success(Image)
    case failure(Error)

    public var image: Image? {
        if case .success(let image) = self { return image }
        return nil
    }
}

extension AsyncImage where Content == Image {
    public init(url: URL?, scale: CGFloat = 1) {
        self.url = url; self.scale = scale; self.transaction = Transaction(); self.makeContent = nil
    }
}

protocol AsyncImageLike {
    var imageURL: URL? { get }
    func phaseView(_ phase: AsyncImagePhase) -> (any View)?
}

extension AsyncImage: AsyncImageLike {
    var imageURL: URL? { url }
    func phaseView(_ phase: AsyncImagePhase) -> (any View)? { makeContent.map { $0(phase) } }
}

final class AsyncImageNode: ContainerNode {
    var loaded: UIImage?
    var requested: URL?
    var phase: AsyncImagePhase = .empty
    var source: (any AsyncImageLike)?
    var customContent = false
    let spinner = UIActivityIndicatorView(style: .gray)

    override init() {
        super.init(container: UIImageView())
        uiView.addSubview(spinner)
        (uiView as! UIImageView).contentMode = .scaleAspectFit
    }

    override func update(_ view: any View, _ env: EnvironmentValues) {
        super.update(view, env)
        guard let source = view as? AsyncImageLike else { return }
        self.source = source
        if let phaseView = source.phaseView(phase) {
            customContent = true
            content = adopt(reconcile(content, phaseView, env))
        }
        guard let url = source.imageURL, requested != url else { return }
        requested = url
        phase = .empty
        if let phaseView = source.phaseView(.empty) { content = adopt(reconcile(content, phaseView, env)) }
        spinner.startAnimating()
        let request = NSURLRequest(url: url)
        NSURLConnection.sendAsynchronousRequest(request as URLRequest, queue: .main) { [weak self] _, data, error in
            guard let self else { return }
            self.spinner.stopAnimating()
            guard let data, let image = UIImage(data: data) else {
                self.setPhase(.failure(error ?? NSError(domain: NSURLErrorDomain, code: NSURLErrorCannotDecodeContentData)))
                return
            }
            self.loaded = image
            if !self.customContent { (self.uiView as! UIImageView).image = image }
            self.setPhase(.success(Image(uiImage: image)))
        }
    }

    func setPhase(_ next: AsyncImagePhase) {
        phase = next
        if let source, let phaseView = source.phaseView(next) {
            content = adopt(reconcile(content, phaseView, env))
        }
        invalidateLayout()
        Updates.flush()
        parent?.flattened.first?.uiView.setNeedsLayout()
    }

    override func computeSize(_ p: ProposedSize) -> CGSize {
        if customContent, let kid = children.first { return kid.sizeThatFits(p) }
        if let loaded { return CGSize(width: p.width ?? loaded.size.width, height: p.height ?? loaded.size.height) }
        return CGSize(width: p.width ?? 40, height: p.height ?? 40)
    }

    override func layoutContents(_ size: CGSize) {
        spinner.frame = CGRect(x: 0, y: 0, width: size.width, height: size.height)
        for kid in children { kid.place(CGRect(origin: .zero, size: size)) }
    }
}
