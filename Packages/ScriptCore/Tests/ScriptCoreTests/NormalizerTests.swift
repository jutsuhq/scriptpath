import Foundation
import Testing
@testable import ScriptCore

@Suite struct NormalizerTests {
    @Test func numbersAndDiacriticsNormalise() {
        #expect(english.key("20") == english.key("twenty"))
        #expect(english.key("Café,") == "cafe")
        #expect(Normalizer(locale: Locale(identifier: "ru_RU")).key("Ёлка!") == "елка")
    }

    @Test func similarAcceptsWordFormsAndTypos() {
        #expect(Normalizer.similar("filming", "filmed"))
        #expect(Normalizer.similar("sentences", "sentense"))
        #expect(!Normalizer.similar("lens", "less"))
        #expect(!Normalizer.similar("a", "i"))
        #expect(Normalizer.similar("снимать", "снимали"))
    }

    @Test func similarRejectsLongerWordsSharingAStem() {
        #expect(!Normalizer.similar("every", "everything"))
        #expect(!Normalizer.similar("under", "understand"))
        #expect(!Normalizer.similar("there", "therefore"))
    }
}
