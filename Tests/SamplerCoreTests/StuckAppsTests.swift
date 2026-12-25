import CSampler
import Testing
@testable import SamplerCore

struct StuckAppsTests {
    @Test func onlyMacOSConfirms() {
        #expect(StuckApps.judge(LS_HANG_NOT_RESPONDING, 15) == true)
        #expect(StuckApps.judge(LS_HANG_WAITING, 6) == false)
        #expect(StuckApps.judge(LS_HANG_WAITING, 2) == nil)
        // Healthy apps report large meaningless times.
        #expect(StuckApps.judge(LS_HANG_NO, 431_000) == nil)
        #expect(StuckApps.judge(LS_HANG_UNKNOWN, 0) == nil)
    }
}
