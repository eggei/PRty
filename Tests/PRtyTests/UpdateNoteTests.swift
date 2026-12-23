import Foundation
import PRtyCore
import Testing

@testable import prty

/// The note at the top of the list while an update waits.
@MainActor @Suite struct TheUpdateNote {
    private let ready = Updater.State.ready(
        Updater.Ready(version: Version("1.3.0")!, app: URL(filePath: "/tmp/updates/1.3.0/unpacked/PRty.app")))

    @Test func dismissingItKeepsTheButtonInSettings() {
        let updater = Updater()
        updater.pretend(ready)
        #expect(updater.noted?.version == Version("1.3.0"))
        updater.dismissNote()
        #expect(updater.noted == nil)
        #expect(updater.installable?.version == Version("1.3.0"))
    }

    @Test func itIsBackWhenPRtyRunsAgain() {
        let before = Updater()
        before.pretend(ready)
        before.dismissNote()
        let after = Updater()
        after.pretend(ready)
        #expect(after.noted != nil)
    }

    @Test func thereIsNoneWhenPRtyCannotReplaceItself() {
        let updater = Updater()
        updater.pretend(ready, canReplace: false)
        #expect(updater.noted == nil)
    }
}
