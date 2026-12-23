import Foundation
import Testing
@testable import MealPlanner

/// Which things on the table are one view from step to step, and slide, and which fade.
struct SetupTableTests {
    private let sam = UUID()

    private func identities(
        on step: SetupStep, isList: Bool = false, isCard: Bool = true, reduceMotion: Bool = true, open: UUID? = nil
    ) -> SetupTable.Identities {
        .init(step: step, openPerson: open, isList: isList, isCard: isCard, reduceMotion: reduceMotion)
    }

    /// From a meal to choose, to what everyone sits round.
    @Test func withReduceMotionTheSandwichFadesBetweenMealsAndLunchOnACard() {
        #expect(identities(on: .together).of(Dish.sandwich) != identities(on: .lunch).of(Dish.sandwich))
        #expect(identities(on: .shop).of(Dish.traybake) != identities(on: .together).of(Dish.traybake))
        // From above a list.
        #expect(identities(on: .family, isList: true).of(Dish.sandwich) != identities(on: .together).of(Dish.sandwich))
    }

    /// It would only blink.
    @Test func aDishThatStaysWhereItIsOnACardDoesNotFade() {
        #expect(identities(on: .family).of(Dish.bolognese) == identities(on: .confirm).of(Dish.bolognese))
        #expect(identities(on: .shop).of(Dish.traybake) == identities(on: .budget).of(Dish.traybake))
        #expect(identities(on: .family).of(Dish.bolognese) == identities(on: .family, open: sam).of(Dish.bolognese))
        #expect(identities(on: .family, isList: true).of(Dish.bolognese)
            == identities(on: .lunch, isList: true).of(Dish.bolognese))
    }

    @Test func theFamilyRoundACardIsTheSameOnEveryStep() {
        for step in SetupStep.allCases {
            for reduceMotion in [true, false] {
                #expect(identities(on: step, reduceMotion: reduceMotion).of(sam) == identities(on: .family).of(sam))
            }
        }
    }

    @Test func onAnIPhoneEverythingFadesWithReduceMotionAndSlidesWithout() {
        let (family, lunch) = (identities(on: .family, isCard: false), identities(on: .lunch, isCard: false))
        #expect(family.of(sam) != lunch.of(sam))
        #expect(family.of(Dish.sandwich) != lunch.of(Dish.sandwich))
        for isCard in [true, false] {
            let (meals, lunch) = (
                identities(on: .together, isCard: isCard, reduceMotion: false),
                identities(on: .lunch, isCard: isCard, reduceMotion: false)
            )
            #expect(meals.of(sam) == lunch.of(sam))
            #expect(meals.of(Dish.sandwich) == lunch.of(Dish.sandwich))
        }
    }
}
