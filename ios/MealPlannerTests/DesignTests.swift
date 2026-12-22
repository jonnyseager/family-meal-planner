import Testing
import SwiftUI
import UIKit
@testable import MealPlanner

struct DesignTests {
    @Test func rubikIsRegistered() {
        #expect(!UIFont.fontNames(forFamilyName: "Rubik").isEmpty)
    }

    @Test func peopleHaveEightColours() {
        #expect(Palette.people.count == 8)
    }

    @Test func onPersonMatchesCheckedPairs() {
        // Resolved in fixed traits, so the test does not rest on Color equality
        // or on the simulator's current appearance.
        for style in [UIUserInterfaceStyle.light, .dark] {
            func resolved(_ color: Color) -> UIColor {
                UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
            }
            let dark = resolved(Palette.onPersonDark)
            let light = resolved(Palette.onPersonLight)
            for index in 0..<16 {
                let expected = [1, 3].contains(index % 8) ? dark : light
                #expect(resolved(Palette.onPerson(index)) == expected, "person index \(index)")
            }
        }
        // In light mode the two differ, so the loop above can tell them apart.
        let lightTraits = UITraitCollection(userInterfaceStyle: .light)
        #expect(UIColor(Palette.onPersonDark).resolvedColor(with: lightTraits)
            != UIColor(Palette.onPersonLight).resolvedColor(with: lightTraits))
    }

    @Test func budgetFraction() {
        #expect(BudgetMeter.fraction(spent: 86, budget: 110) == 86.0 / 110.0)
        #expect(BudgetMeter.fraction(spent: 130, budget: 110) == 1)
        #expect(BudgetMeter.fraction(spent: 5, budget: 0) == 1)
    }
}
