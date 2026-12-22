import Testing
import UIKit

struct PicturesTests {
    @Test(arguments: ["traybake", "bolognese", "sandwich", "porridge"])
    func dishIsASquare(name: String) throws {
        let image = try #require(UIImage(named: name))
        #expect(image.size.width == image.size.height)
    }

    @Test func clothHasALightAndADarkVersion() throws {
        let images = try [UIUserInterfaceStyle.light, .dark].map {
            try #require(UIImage(named: "Cloth", in: nil, compatibleWith: UITraitCollection(userInterfaceStyle: $0)))
        }
        #expect(images[0].pngData() != images[1].pngData())
    }
}
