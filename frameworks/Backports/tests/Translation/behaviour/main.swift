import Foundation

var failures = 0

func expect(_ holds: Bool, _ what: String) {
    if !holds {
        print("FAIL \(what)")
        failures += 1
    }
}

func isRefusal(_ error: Error?, _ wanted: TranslationError) -> Bool {
    guard let error else { return false }
    return wanted ~= error
}

let english = Locale.Language(identifier: "en")
let french = Locale.Language(identifier: "fr")

let availability = LanguageAvailability()
let languages = await availability.supportedLanguages
expect(languages.isEmpty, "no language is supported on this release")
expect(await availability.status(from: english, to: french) == .unsupported, "a pair is reported unsupported")
expect(try await availability.status(for: "hello", to: french) == .unsupported, "a text is reported unsupported")
do {
    _ = try await availability.status(for: "", to: french)
    expect(false, "an empty text is refused by status(for:)")
} catch {
    expect(isRefusal(error, .nothingToTranslate), "an empty text is refused with nothingToTranslate by status(for:)")
}

let pair = TranslationSession(source: english, target: french)
do {
    _ = try await pair.translate("hello")
    expect(false, "a pair translates")
} catch {
    expect(isRefusal(error, .unsupportedLanguagePairing), "translate of a supported-looking pair throws unsupportedLanguagePairing")
}
do {
    _ = try await pair.translate("")
    expect(false, "an empty text translates")
} catch {
    expect(isRefusal(error, .nothingToTranslate), "translate of an empty text throws nothingToTranslate")
}

let noTarget = TranslationSession(source: english, target: nil)
do {
    _ = try await noTarget.translate("hello")
    expect(false, "a session with no target translates")
} catch {
    expect(isRefusal(error, .unsupportedTargetLanguage), "a session with no target throws unsupportedTargetLanguage")
}

let noSource = TranslationSession(source: nil, target: french)
do {
    _ = try await noSource.translate("hello")
    expect(false, "a session with no source translates")
} catch {
    expect(isRefusal(error, .unableToIdentifyLanguage), "a session with no source throws unableToIdentifyLanguage")
}

do {
    _ = try await pair.translations(from: [TranslationSession.Request(sourceText: "hello")])
    expect(false, "a batch translates")
} catch {
    expect(isRefusal(error, .unsupportedLanguagePairing), "translations(from:) throws the pair refusal of its first request")
}
do {
    _ = try await pair.prepareTranslation()
    expect(false, "preparing a pair succeeds")
} catch {
    expect(isRefusal(error, .unsupportedLanguagePairing), "prepareTranslation throws unsupportedLanguagePairing for a pair")
}
do {
    _ = try await noTarget.prepareTranslation()
    expect(false, "preparing a session with no target succeeds")
} catch {
    expect(isRefusal(error, .unsupportedTargetLanguage), "prepareTranslation throws unsupportedTargetLanguage with no target")
}

let batch = pair.translate(batch: [TranslationSession.Request(sourceText: "hello"), TranslationSession.Request(sourceText: "")])
var iterator = batch.makeAsyncIterator()
do {
    _ = try await iterator.next()
    expect(false, "the batch yields a response")
} catch {
    expect(isRefusal(error, .unsupportedLanguagePairing), "the batch's first refusal is unsupportedLanguagePairing")
}

if failures > 0 {
    exit(1)
}
print("ok: translation refusals name the missing piece, and availability reports unsupported")
