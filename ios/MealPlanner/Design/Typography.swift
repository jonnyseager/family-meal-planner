import SwiftUI

// Sizes are at the default text size. All of them follow Dynamic Type.
// Rubik is for headings and figures only; everything else is SF Pro.
extension Font {
    static let largeTitleRubik = Font.custom("Rubik", size: 32, relativeTo: .largeTitle).weight(.semibold)
    /// A screen's title in a wide window.
    static let wideTitleRubik = Font.custom("Rubik", size: 40, relativeTo: .largeTitle).weight(.semibold)
    /// The first title of family setup, on a sheet. On a card it is `largeTitleRubik`.
    static let setupTitleRubik = Font.custom("Rubik", size: 30, relativeTo: .largeTitle).weight(.semibold)
    /// A question in family setup.
    static let questionRubik = Font.custom("Rubik", size: 27, relativeTo: .title).weight(.semibold)
    /// What a screen with nothing on it yet has to say.
    static let headingRubik = Font.custom("Rubik", size: 22, relativeTo: .title2).weight(.semibold)
    static let titleRubik = Font.custom("Rubik", size: 19, relativeTo: .title3).weight(.medium)
    static let headlineRubik = Font.custom("Rubik", size: 15, relativeTo: .subheadline).weight(.medium)
    static let figure = Font.custom("Rubik", size: 17, relativeTo: .headline).weight(.semibold)
    /// A number that has a screen to itself.
    static let largeFigure = Font.custom("Rubik", size: 76, relativeTo: .largeTitle).weight(.semibold)
    /// An invite code to send.
    static let inviteFigure = Font.custom("Rubik", size: 42, relativeTo: .largeTitle).weight(.semibold)
    static let codeFigure = Font.custom("Rubik", size: 26, relativeTo: .title).weight(.semibold)

    /// 17 regular.
    static let bodyText = Font.system(.body)
    /// 15 regular.
    static let noteText = Font.system(.subheadline)
    /// 13 medium. The callout style is 16, so it is scaled down.
    static let calloutText = Font.system(.callout, weight: .medium).scaled(by: 13.0 / 16.0)
    /// 12 semibold.
    static let captionText = Font.system(.caption, weight: .semibold)
    /// 16 semibold: a caption in a wide window.
    static let wideCaptionText = Font.system(.callout, weight: .semibold)
}
