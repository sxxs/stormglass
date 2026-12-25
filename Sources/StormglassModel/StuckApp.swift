/// An app that no longer answers clicks and keys.
public struct StuckApp: Sendable, Equatable, Identifiable {
    public var id: Int32
    public var name: String
    /// Since the first click, key or other event it left unanswered. 0 when unknown.
    public var seconds: Double
    /// macOS itself calls the app "Not Responding". Before that it is only slow.
    public var isConfirmed: Bool
    public init(id: Int32, name: String, seconds: Double, isConfirmed: Bool) {
        self.id = id; self.name = name; self.seconds = seconds; self.isConfirmed = isConfirmed
    }
}
