#if os(iOS)
@testable import Identified
import Testing

/// Keyframes from the mockup's "Verified shield" (identified-ui-white.html).
@Test func verifiedCelebrationStartsHiddenAndSettles() {
    #expect(VerifiedCelebration.burst(0).scale == 0)
    #expect(VerifiedCelebration.burst(0).rotation == -40)
    #expect(VerifiedCelebration.shield(0.2) == 0)
    #expect(VerifiedCelebration.tick(0.5) == 0)
    #expect(VerifiedCelebration.bit(1).opacity == 0)

    let end = VerifiedCelebration.duration
    #expect(abs(VerifiedCelebration.burst(end).scale - 1) < 1e-9)
    #expect(abs(VerifiedCelebration.burst(end).rotation) < 1e-9)
    #expect(abs(VerifiedCelebration.shield(end) - 1) < 1e-9)
    #expect(VerifiedCelebration.tick(end) == 1)
    #expect(VerifiedCelebration.bit(end).opacity == 0)
}

@Test func verifiedCelebrationShieldOvershootsAndConfettiShows() {
    #expect(abs(VerifiedCelebration.shield(0.9) - 1.12) < 1e-9)
    #expect(VerifiedCelebration.bit(2).opacity == 1)
    #expect(VerifiedCelebration.burst(0.4).scale > 1)
}
#endif
