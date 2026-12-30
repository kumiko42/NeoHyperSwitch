/// A bounded "most recently used" list without duplicates; index 0 is the
/// most recent element.
struct RecencyList<Element: Hashable> {
    let limit: Int
    private(set) var elements: [Element] = []

    init(limit: Int, elements: [Element] = []) {
        self.limit = limit
        for element in elements where self.elements.count < limit && !self.elements.contains(element) {
            self.elements.append(element)
        }
    }

    var first: Element? { elements.first }

    /// Moves `element` to the front, inserting it if it is new.
    mutating func promote(_ element: Element) {
        guard elements.first != element else { return }
        if let index = elements.firstIndex(of: element) {
            elements.remove(at: index)
        } else if elements.count >= limit {
            elements.removeLast()
        }
        elements.insert(element, at: 0)
    }
}
