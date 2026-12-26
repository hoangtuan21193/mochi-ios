import Testing
@testable import Mochi

/// The stored partner state is a key; the screen says what it means.
struct HouseholdStatusTests {
    @Test func storedKeysAreNeverShownRaw() {
        #expect(Household(partnerState: "invited").partnerStatus != "invited")
        #expect(Household(partnerState: "joined").partnerStatus != "joined")
    }
}
