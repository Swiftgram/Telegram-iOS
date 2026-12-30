// Compiled together with GhostSettings.swift and GhostReads.swift by the checks job.
@main
struct GhostTests {
    static func main() {
        settings()
        reads()
        releases()
        threads()
        chats()
        print("GhostTests passed")
    }

    static func chats() {
        let everything = GhostSettings().setting(.enabled, true)
        let never = everything.applying(.never)
        precondition(!never.hidesReads && !never.hidesTyping && !never.hidesStoryViews)
        // Online is one for the whole account.
        precondition(never.hidesOnline)
        precondition(everything.applying(nil) == everything)

        // The mode is off, and hides in one chat only.
        let always = GhostSettings(on: [.hideOnline, .offlineAfterSending]).applying(.always)
        precondition(always.hidesReads && always.hidesTyping && always.hidesStoryViews)
        precondition(!always.hidesOnline && !always.goesOfflineAfterSending)
        // The choice fills in what the main settings leave visible, and keeps the rest.
        let onlineOnly = GhostSettings(on: [.enabled, .hideOnline]).applying(.always)
        precondition(onlineOnly.hidesReads && onlineOnly.hidesOnline)
        precondition(!always.hidesPlayback(isSelfDestructing: true))

        var chats = GhostChats(stored: ["1": 1, "-2": 2, "3": 9, "x": 1])
        precondition(chats[1] == .always && chats[-2] == .never && chats[3] == nil)
        chats[1] = nil
        precondition(chats.stored == ["-2": 2])

        precondition(!GhostTimer.isOver(until: nil, now: 100))
        precondition(!GhostTimer.isOver(until: 101, now: 100))
        precondition(GhostTimer.isOver(until: 100, now: 100))
    }

    static func settings() {
        let off = GhostSettings()
        precondition(!off.isEnabled && !off.hidesReads && !off.hidesOnline && !off.hidesTyping && !off.hidesStoryViews)
        precondition(!off.goesOfflineAfterSending && !off.readsOnReply)

        // The main switch alone turns on everything that hides, and nothing else.
        let on = off.setting(.enabled, true)
        precondition(on.hidesReads && on.hidesOnline && on.hidesTyping && on.hidesStoryViews)
        precondition(!on.goesOfflineAfterSending && !on.readsOnReply)

        // A choice survives the main switch.
        let onlyReads = GhostSettings(on: [.hideReads]).setting(.enabled, true)
        precondition(onlyReads.hidesReads && !onlyReads.hidesOnline)
        let paused = onlyReads.setting(.enabled, false)
        precondition(!paused.hidesReads && paused.isOn(.hideReads))

        // Nothing to read on reply unless reads are hidden.
        precondition(!GhostSettings(on: [.enabled, .readOnReply]).readsOnReply)
        precondition(GhostSettings(on: [.enabled, .hideReads, .readOnReply]).readsOnReply)

        precondition(onlyReads.hidesPlayback(isSelfDestructing: false))
        precondition(!onlyReads.hidesPlayback(isSelfDestructing: true))
        precondition(!off.hidesPlayback(isSelfDestructing: false))
    }

    static func reads() {
        // Off and never used: as upstream, nothing stored.
        var reads = GhostReads()
        precondition(reads.push(peerId: 1, mark: 10, hidesReads: false) == .untouched)
        precondition(reads == GhostReads())
        precondition(reads.push(peerId: 1, mark: 0, hidesReads: true) == .untouched)

        // Hidden, and the same answer however often it is asked.
        precondition(reads.push(peerId: 1, mark: 10, hidesReads: true) == .withhold)
        let once = reads
        precondition(reads.push(peerId: 1, mark: 10, hidesReads: true) == .withhold)
        precondition(reads == once)
        precondition(reads.withheld(peerId: 1) == [0: 10])

        // Turned off: the old read does not leave by itself.
        precondition(reads.push(peerId: 1, mark: 10, hidesReads: false) == .withhold)
        // Another chat is not affected.
        precondition(reads.push(peerId: 2, mark: 5, hidesReads: false) == .untouched)
        // Reading newer messages with it off is the user's own action.
        precondition(reads.push(peerId: 1, mark: 12, hidesReads: false) == .send(12))
        reads.sent(peerId: 1, mark: 12)
        precondition(reads == GhostReads())
    }

    static func releases() {
        var reads = GhostReads()
        // Off, nothing withheld: upstream's own push is enough.
        precondition(!reads.release(peerId: 1, mark: 10, hidesReads: false))
        precondition(reads == GhostReads())

        _ = reads.push(peerId: 1, mark: 10, hidesReads: true)
        precondition(reads.release(peerId: 1, mark: 10, hidesReads: true))
        precondition(reads.withheld(peerId: 1).isEmpty)
        precondition(reads.push(peerId: 1, mark: 10, hidesReads: true) == .send(10))
        // Not sent yet (no network): still allowed.
        precondition(reads.push(peerId: 1, mark: 10, hidesReads: true) == .send(10))

        // Newer messages read meanwhile are hidden; only the allowed part goes.
        let push = reads.push(peerId: 1, mark: 15, hidesReads: true)
        precondition(push == .send(10) && push.limiting(15) == 10)
        reads.sent(peerId: 1, mark: 10)
        precondition(reads.push(peerId: 1, mark: 15, hidesReads: true) == .withhold)
        precondition(reads.withheld(peerId: 1) == [0: 15])

        // Released after the mode is turned off.
        precondition(reads.release(peerId: 1, mark: 15, hidesReads: false))
        precondition(reads.push(peerId: 1, mark: 15, hidesReads: false) == .send(15))
        reads.sent(peerId: 1, mark: 15)
        precondition(reads == GhostReads())

        // Marked read in the ghost mode before anything was withheld.
        precondition(reads.release(peerId: 3, mark: 7, hidesReads: true))
        precondition(reads.push(peerId: 3, mark: 7, hidesReads: true) == .send(7))

        precondition(GhostReadPush.untouched.limiting(9) == 9 && GhostReadPush.send(20).limiting(9) == 9)
    }

    static func threads() {
        var reads = GhostReads()
        precondition(reads.push(peerId: 1, threadId: 100, mark: 10, hidesReads: true) == .withhold)
        precondition(reads.push(peerId: 1, threadId: 200, mark: 20, hidesReads: true) == .withhold)
        precondition(reads.withheld(peerId: 1) == [100: 10, 200: 20])
        precondition(reads.withheld(peerId: 1, threadId: 200) == [200: 20])
        precondition(reads.withheld(peerId: 1, threadId: 0).isEmpty)
        precondition(reads.release(peerId: 1, threadId: 100, mark: 10, hidesReads: true))
        precondition(reads.push(peerId: 1, threadId: 100, mark: 10, hidesReads: true) == .send(10))
        precondition(reads.push(peerId: 1, threadId: 200, mark: 20, hidesReads: true) == .withhold)
    }
}
