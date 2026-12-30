/// A key press, copied out of the event tap so it can cross threads.
struct KeyEventData: Sendable {
    let keyCode: Int64
    let characters: String
    let hasCommand: Bool
    let hasShift: Bool
    let hasControl: Bool
    let hasOption: Bool
}
