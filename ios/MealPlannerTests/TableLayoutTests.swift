import CoreGraphics
import Testing
@testable import MealPlanner

struct TableLayoutTests {
    let phone = CGSize(width: 393, height: 852)

    @Test func signInMatchesTheMockup() {
        #expect(TableLayout.plates(for: .signIn, in: phone, clearOf: nil) == [
            Plate(dish: .sandwich, centre: CGPoint(x: 58, y: 52), diameter: 190),
            Plate(dish: .traybake, centre: CGPoint(x: 300, y: 146), diameter: 290),
            Plate(dish: .bolognese, centre: CGPoint(x: 52, y: 298), diameter: 250),
            Plate(dish: .porridge, centre: CGPoint(x: 262, y: 388), diameter: 170),
        ])
    }

    @Test func dishesShrinkOnAShortPhone() throws {
        let traybake = try #require(TableLayout.plates(for: .signIn, in: CGSize(width: 375, height: 667), clearOf: nil)
            .first { $0.dish == .traybake })
        #expect(abs(traybake.diameter - 290 * 667 / 852) < 0.01)
        #expect(abs(traybake.centre.x - 300 * 375 / 393) < 0.01)
    }

    @Test func nothingIsOnTheTableWhileLoading() {
        #expect(TableLayout.plates(for: .loading, in: phone, clearOf: nil).isEmpty)
        #expect(TableLayout.plates(for: .loading, in: CGSize(width: 1210, height: 834), clearOf: nil).isEmpty)
    }

    @Test func aDishUnderWordsIsLeftOut() {
        let twoAdults = CGRect(x: 20, y: 92, width: 353, height: 376)
        #expect(TableLayout.plates(for: .who, in: phone, clearOf: twoAdults).map(\.dish) == [.traybake, .sandwich])
        let fourAdults = CGRect(x: 20, y: 92, width: 353, height: 600)
        #expect(TableLayout.plates(for: .who, in: phone, clearOf: fourAdults).isEmpty)
        // The corner of the frame round a plate is not the plate.
        let corner = CGRect(x: 0, y: 576, width: 2, height: 2)
        #expect(TableLayout.plates(for: .who, in: phone, clearOf: corner).count == 2)
    }

    @Test func aNarrowWindowUsesThePhoneLayout() {
        #expect(!TableLayout.isCard(width: 440))
        #expect(!TableLayout.isCard(width: 599))
        #expect(TableLayout.isCard(width: 600))
        #expect(TableLayout.isCard(width: 834))
    }

    @Test func aCardKeepsTheDishesStill() {
        let pad = CGSize(width: 1210, height: 834)
        let signIn = TableLayout.plates(for: .signIn, in: pad, clearOf: nil)
        #expect(signIn.count == 4)
        #expect(signIn == TableLayout.plates(for: .start, in: pad, clearOf: nil))
    }
}
