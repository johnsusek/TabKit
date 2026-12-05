import Foundation
@testable import TabKit
import Testing

@Suite struct LocalizationTests {
  @Test func everyLanguageTranslatesEveryString() throws {
    let english = try #require(Bundle.module.url(forResource: "Localizable", withExtension: "strings", subdirectory: nil, localization: "en"))
    let keys = try #require(NSDictionary(contentsOf: english) as? [String: String]).keys.sorted()
    let languages = Bundle.module.localizations.filter { $0 != "en" && $0 != "Base" }
    #expect(languages.count == 10)

    for language in languages {
      let url = try #require(Bundle.module.url(forResource: "Localizable", withExtension: "strings", subdirectory: nil, localization: language))
      let table = try #require(NSDictionary(contentsOf: url) as? [String: String])
      #expect(table.keys.sorted() == keys, "\(language)")
    }
  }

  @Test func menusFollowTheLocale() {
    var close = LocalizedStringResource.tabClose
    close.locale = Locale(identifier: "de")
    #expect(String(localized: close) == "Tab schließen")
  }
}
