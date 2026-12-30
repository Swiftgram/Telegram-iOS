/// What each action is refused for, written out by hand: a change of the rule must be a change here too.
private let chatReasons: Set<ContentReason> = [.message, .group, .channel, .peer, .me]
private let expected: [ContentAction: Set<ContentReason>] = [
    .copy: chatReasons,
    .forward: chatReasons.union([.secretChat, .timer]),
    .save: chatReasons.union([.timer, .paid]),
    .autosave: chatReasons.union([.secretChat, .timer, .paid]),
    .share: chatReasons.union([.timer, .paid]),
    .capture: chatReasons.union([.secretChat, .timer, .paid, .verificationCodes])
]

private func facts(_ reasons: Set<ContentReason> = [], peer: Bool? = false, me: Bool? = false) -> ContentFacts {
    return ContentFacts(
        message: reasons.contains(.message),
        group: reasons.contains(.group),
        channel: reasons.contains(.channel),
        peer: reasons.contains(.peer) ? true : peer,
        me: reasons.contains(.me) ? true : me,
        secretChat: reasons.contains(.secretChat),
        timer: reasons.contains(.timer),
        paid: reasons.contains(.paid),
        verificationCodes: reasons.contains(.verificationCodes)
    )
}

private func allCombinations() -> [Set<ContentReason>] {
    return ContentReason.allCases.reduce([[]]) { sets, reason in
        sets + sets.map { $0.union([reason]) }
    }
}

@main
struct ContentAccessTests {
    static func main() {
        self.nothingIsRefusedWithoutAReason()
        self.everyReasonRefusesItsActions()
        self.chatTypes()
        self.addingAReasonNeverAllows()
        self.unknownIsNeverAllowed()
        self.originsAreSeparate()
        self.ownSwitchLiftsOnlyItsOwnLimit()
        self.autosaveNeedsACertainYes()
        print("Content access: ok")
    }

    static func nothingIsRefusedWithoutAReason() {
        for action in ContentAction.allCases {
            precondition(contentDecision(action, facts: facts()) == .allowed, "\(action)")
        }
    }

    static func everyReasonRefusesItsActions() {
        precondition(expected.count == ContentAction.allCases.count)
        for action in ContentAction.allCases {
            for reason in ContentReason.allCases {
                let decision = contentDecision(action, facts: facts([reason]))
                precondition(decision == (expected[action]!.contains(reason) ? .denied(reason) : .allowed), "\(action) \(reason)")
            }
        }
    }

    static func chatTypes() {
        // A private chat, also with a bot: either side's switch closes it.
        for reason in [ContentReason.peer, .me] {
            for action in ContentAction.allCases {
                precondition(contentDecision(action, facts: facts([reason])) == .denied(reason))
            }
        }
        // A basic group, and a channel; a supergroup is a channel for Telegram.
        for reason in [ContentReason.group, .channel] {
            for action in ContentAction.allCases {
                precondition(contentDecision(action, facts: facts([reason])) == .denied(reason))
            }
        }
        // A protected message stays protected in a chat without the switch.
        for action in ContentAction.allCases {
            precondition(contentDecision(action, facts: facts([.message])) == .denied(.message))
        }
        // A secret chat: Telegram lets the user save by hand, nothing leaves by itself.
        precondition(contentDecision(.save, facts: facts([.secretChat])) == .allowed)
        precondition(contentDecision(.save, facts: facts([.secretChat, .timer])) == .denied(.timer))
        precondition(contentDecision(.autosave, facts: facts([.secretChat])) == .denied(.secretChat))
        precondition(contentDecision(.forward, facts: facts([.secretChat])) == .denied(.secretChat))
    }

    static func addingAReasonNeverAllows() {
        for reasons in allCombinations() {
            for action in ContentAction.allCases {
                let denials = Set(contentDenials(action, facts: facts(reasons)))
                precondition(denials == reasons.intersection(expected[action]!), "\(action) \(reasons)")
                if case .denied = contentDecision(action, facts: facts(reasons)) {
                    for added in ContentReason.allCases {
                        guard case .denied = contentDecision(action, facts: facts(reasons.union([added]))) else {
                            preconditionFailure("\(added) allowed \(action) with \(reasons)")
                        }
                    }
                }
            }
        }
    }

    static func unknownIsNeverAllowed() {
        for (peer, me) in [(nil, false), (false, nil), (nil, nil)] as [(Bool?, Bool?)] {
            for action in ContentAction.allCases {
                precondition(contentDecision(action, facts: facts(peer: peer, me: me)) == .unknown)
                // A known refusal does not wait for the rest.
                precondition(contentDecision(action, facts: facts([.message], peer: peer, me: me)) == .denied(.message))
            }
        }
        precondition(contentDecision(.copy, facts: facts([.me], peer: nil)) == .denied(.me))
    }

    static func originsAreSeparate() {
        let origins = Dictionary(grouping: ContentReason.allCases, by: { $0.origin }).mapValues { Set($0) }
        precondition(origins == [
            .me: [.me],
            .owner: [.peer, .group, .channel, .timer],
            .telegram: [.message, .secretChat, .paid, .verificationCodes]
        ])
    }

    static func ownSwitchLiftsOnlyItsOwnLimit() {
        for reasons in allCombinations() where !reasons.contains(.me) {
            for action in ContentAction.allCases {
                let others = contentDenials(action, facts: facts(reasons))
                let both = contentDenials(action, facts: facts(reasons.union([.me])))
                precondition(both == others + [.me], "my own switch comes last and changes nothing else")
            }
        }
        // So the user is told of their own switch only when turning it off would help.
        precondition(contentDecision(.copy, facts: facts([.peer, .me])) == .denied(.peer))
    }

    static func autosaveNeedsACertainYes() {
        precondition(allowsAutosave(facts: facts()))
        precondition(!allowsAutosave(facts: facts(peer: nil)))
        precondition(!allowsAutosave(facts: facts(me: nil)))
        for reason in expected[.autosave]! {
            precondition(!allowsAutosave(facts: facts([reason])), "\(reason)")
        }
    }
}
