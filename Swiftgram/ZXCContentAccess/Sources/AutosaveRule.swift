/// Nobody taps anything here, so a chat whose data is not loaded counts as protected.
public func allowsAutosave(facts: ContentFacts) -> Bool {
    return contentDecision(.autosave, facts: facts) == .allowed
}
