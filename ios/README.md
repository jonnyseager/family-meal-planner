# Meal Planner (iOS)

Native SwiftUI app for iPhone and iPad. Needs Xcode with the iOS 26 SDK or later.

## Set up

1. Install XcodeGen: `brew install xcodegen`.
2. Create `ios/Config/Team.xcconfig` (untracked) with `DEVELOPMENT_TEAM = <your team id>`.
3. Generate the project: `cd ios && xcodegen`. The `.xcodeproj` is not committed.

## Build and test

Pick a simulator from `xcrun simctl list devices available`, then from `ios/`:

    xcodebuild build -scheme MealPlanner -configuration Debug \
      -destination 'platform=iOS Simulator,name=<device>'

    # Whole scheme, UI tests included
    xcodebuild test -scheme MealPlanner \
      -destination 'platform=iOS Simulator,name=<device>'

    # Unit tests only
    xcodebuild test -scheme MealPlanner \
      -destination 'platform=iOS Simulator,name=<device>' \
      -only-testing:MealPlannerTests

If UI tests fail with "The keyboard did not arrive", the simulator is hiding its on-screen
keyboard, as it does when it takes a hardware one to be attached. A restart does not always cure it.
Turn that off, restart the simulator, and put it back to `true` afterwards:

    xcrun simctl spawn <device> defaults write com.apple.keyboard.preferences \
      AutomaticMinimizationEnabled -bool false

Debug builds talk to the `ios-dev` Supabase branch. Release builds use production.
Settings live in `ios/Config/*.xcconfig`; publishable keys are public by design.
