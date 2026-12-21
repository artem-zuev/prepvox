import Foundation
import Testing
@testable import PrepvoxCore

@Suite struct UncachedSessionTests {
    @Test func keepsNoRequestsOrCookiesOnDisk() {
        let configuration = URLSession.uncached.configuration
        #expect(configuration.urlCache == nil)
        #expect(configuration.httpCookieStorage !== HTTPCookieStorage.shared)
    }
}
