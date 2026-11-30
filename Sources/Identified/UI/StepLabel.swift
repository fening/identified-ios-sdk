import IdentifiedCore

enum StepLabel {
    /// "Step 2 of 5", as the web's progress header reads.
    static func text(_ position: StepPosition, copy: L10n = .application) -> String {
        copy.format("flow.step", position.step, position.total)
    }
}
