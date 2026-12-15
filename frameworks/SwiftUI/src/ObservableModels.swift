#if !REV_NO_FIELD_REFLECTION
import UIKit
import Observation

@propertyWrapper @dynamicMemberLookup
public struct Bindable<Value: AnyObject & Observable> {
    public var wrappedValue: Value
    public var projectedValue: Bindable<Value> { self }
    public init(wrappedValue: Value) { self.wrappedValue = wrappedValue }
    public init(_ wrappedValue: Value) { self.wrappedValue = wrappedValue }
    public init(projectedValue: Bindable<Value>) { self = projectedValue }
    public subscript<Subject>(dynamicMember keyPath: ReferenceWritableKeyPath<Value, Subject>) -> Binding<Subject> {
        let object = wrappedValue
        return Binding(get: { object[keyPath: keyPath] }, set: { object[keyPath: keyPath] = $0 })
    }
}

extension Bindable: Identifiable where Value: Identifiable {
    public var id: Value.ID { wrappedValue.id }
}

struct ObservableObjectKey<T: AnyObject & Observable>: EnvironmentKey {
    static var defaultValue: T? { nil }
}

extension EnvironmentValues {
    public subscript<T: AnyObject & Observable>(objectType: T.Type) -> T? {
        get { self[ObservableObjectKey<T>.self] }
        set { self[ObservableObjectKey<T>.self] = newValue }
    }
    subscript<T: AnyObject & Observable>(observed identity: ObjectIdentifier) -> T? {
        get { self[ObservableObjectKey<T>.self] }
        set { self[ObservableObjectKey<T>.self] = newValue }
    }
}

extension Environment {
    public init<T: AnyObject & Observable>(_ objectType: T.Type) where Value == T? {
        self.init(\EnvironmentValues.[observed: ObjectIdentifier(objectType)])
    }
}

extension View {
    public func environment<T: AnyObject & Observable>(_ object: T?) -> some View {
        _ModifiedView(content: self, modifier: EnvironmentModifier(apply: { $0[ObservableObjectKey<T>.self] = object }, onUpdate: nil))
    }
}
#endif
