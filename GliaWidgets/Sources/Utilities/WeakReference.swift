/// Holds an object without retaining it, for places where a weak reference
/// can't be declared directly, such as an enum's associated value.
struct WeakReference<Object: AnyObject> {
    private(set) weak var object: Object?

    init(_ object: Object) {
        self.object = object
    }
}
