/// What the user has tried with the shortcut so far. Pure: told what the trigger machine made of each event.
struct Practice: Equatable {
    enum Step: CaseIterable { case hold, tap, topThree }

    private(set) var done: Set<Step> = []

    /// The one to try next.
    var next: Step? { Step.allCases.first { !done.contains($0) } }

    mutating func observe(_ event: TriggerMachine.Event, from old: TriggerMachine.State, to new: TriggerMachine.State) {
        switch (event, old, new) {
        case (.release, .held, .hidden): done.insert(.hold)
        case (.release, .held, .latched): done.insert(.tap)
        case (.switchView, _, .latched(expanded: true)), (.switchView, _, .held(_, expanded: true)),
             (.press(expanded: true, _), _, .held), (.press(expanded: true, _), _, .latched): done.insert(.topThree)
        default: break
        }
    }
}
