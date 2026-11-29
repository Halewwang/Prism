import Foundation
import Testing
@testable import PrismCore

@Test func sanitizerRemovesFragmentAndSensitiveParameters() {
    let input = URL(string: "https://example.com/doc?id=42&token=secret&utm_source=mail#section")!

    let sanitized = URLSanitizer.default.sanitize(input)

    #expect(sanitized?.absoluteString == "https://example.com/doc?id=42")
}

@Test func sanitizerRemovesCaseInsensitiveExactPrefixAndDuplicateSensitiveNames() {
    let input = URL(string: "https://example.com/doc?safe=one&Token=first&token=second&%75tm_campaign=spring&mytoken=allowed&note=token&AUTHORIZATION=third&utm_%73ource=mail&safe=two#section")!

    let sanitized = URLSanitizer.default.sanitize(input)

    #expect(sanitized?.absoluteString == "https://example.com/doc?safe=one&mytoken=allowed&note=token&safe=two")
}

@Test func sanitizerRemovesExpandedCredentialAndAPISecretParameterNames() {
    let input = URL(string: "https://example.com/doc?safe=one&PASSWORD=redacted&%73ecret=redacted&api_key=redacted&client_secret=redacted&refresh_token=redacted&safe=two#fragment")!

    let sanitized = URLSanitizer.default.sanitize(input)

    #expect(sanitized?.absoluteString == "https://example.com/doc?safe=one&safe=two")
}

@Test func sanitizerRemovesBoundarySeparatedCredentialNamesWithoutRemovingSafeWords() {
    let input = URL(string: "https://example.com/doc?safe=one&disposable_login_token=redacted&user_code=redacted&x-amz-signature=redacted&mytoken=kept&safe=two")!

    let sanitized = URLSanitizer.default.sanitize(input)

    #expect(sanitized?.absoluteString == "https://example.com/doc?safe=one&mytoken=kept&safe=two")
}

@Test func sanitizerRemovesCamelCaseSensitiveNamesWithoutRemovingSafeWords() {
    let input = URL(string: "https://example.com/doc?safe=one&accessToken=redacted&refreshToken=redacted&idToken=redacted&sessionId=redacted&apiKey=redacted&clientSecret=redacted&monkey=kept&compass=kept&safe=two")!

    let sanitized = URLSanitizer.default.sanitize(input)

    #expect(sanitized?.absoluteString == "https://example.com/doc?safe=one&monkey=kept&compass=kept&safe=two")
}

@Test func sanitizerRemovesQueryDelimiterWhenEveryItemIsSensitive() {
    let input = URL(string: "custom://user:pass@example.com:8080/doc?code=one&STATE=two&fbclid=three#section")!

    let sanitized = URLSanitizer.default.sanitize(input)

    #expect(sanitized?.absoluteString == "custom://example.com:8080/doc")
    #expect(sanitized?.user == nil)
    #expect(sanitized?.password == nil)
}

@Test func sanitizerRemovesHTTPUserInfoBeforeHistoryCanPersistOrReplayIt() {
    let input = URL(string: "https://private-user:private-password@example.com/doc?safe=kept#section")!

    let sanitized = URLSanitizer.default.sanitize(input)

    #expect(sanitized?.absoluteString == "https://example.com/doc?safe=kept")
    #expect(sanitized?.user == nil)
    #expect(sanitized?.password == nil)
}

@Test func sanitizerRemovesFragmentWhenThereIsNoQuery() {
    let input = URL(string: "https://example.com/doc#section")!

    let sanitized = URLSanitizer.default.sanitize(input)

    #expect(sanitized?.absoluteString == "https://example.com/doc")
}

@Test func sanitizerPreservesTheOriginalEncodingOfSafeQuerySegments() {
    let input = URL(string: "https://example.com/doc?safe=%2B%20%25&token=redacted")!

    let sanitized = URLSanitizer.default.sanitize(input)

    #expect(sanitized?.absoluteString == "https://example.com/doc?safe=%2B%20%25")
}

@Test(arguments: [
    "https://example.com/doc?token=redacted&",
    "https://example.com/doc?&token=redacted",
    "https://example.com/doc?token=redacted&&state=redacted"
])
func sanitizerRemovesDelimiterOnlySegmentsWhenNoSafeSegmentsRemain(_ input: String) {
    let sanitized = URLSanitizer.default.sanitize(URL(string: input)!)

    #expect(sanitized?.absoluteString == "https://example.com/doc")
}

@Test func sanitizerRetainsARealEmptyNameItem() {
    let input = URL(string: "https://example.com/doc?=value&token=redacted")!

    let sanitized = URLSanitizer.default.sanitize(input)

    #expect(sanitized?.absoluteString == "https://example.com/doc?=value")
}

@Test(arguments: [
    "token",
    "access_token",
    "auth",
    "authorization",
    "code",
    "state",
    "session",
    "session_id",
    "signature",
    "gclid",
    "fbclid",
    "password",
    "secret",
    "api_key",
    "client_secret",
    "refresh_token"
])
func sanitizerRemovesEveryCaseInsensitiveExactSensitiveName(_ name: String) {
    let input = URL(string: "https://example.com/doc?safe=keep&\(name.uppercased())=redacted&safe=again")!

    let sanitized = URLSanitizer.default.sanitize(input)

    #expect(sanitized?.absoluteString == "https://example.com/doc?safe=keep&safe=again")
}

@Test func sanitizerRemovesPercentEncodedSensitiveNamesAndUTMNames() {
    let input = URL(string: "https://example.com/doc?%74oken=redacted&%75tm_campaign=mail&safe=keep")!

    let sanitized = URLSanitizer.default.sanitize(input)

    #expect(sanitized?.absoluteString == "https://example.com/doc?safe=keep")
}

@Test func sanitizerRetainsSensitiveTextInsideSafeNamesAndValuesWithoutReencoding() {
    let input = URL(string: "custom://example/doc?mytoken=kept%2B&note=token%20value&safe=authorization%25&token=redacted#fragment")!

    let sanitized = URLSanitizer.default.sanitize(input)

    #expect(sanitized?.absoluteString == "custom://example/doc?mytoken=kept%2B&note=token%20value&safe=authorization%25")
}

@Test func sanitizerFailsClosedWhenAParameterNameCannotBeDecoded() {
    let input = URL(string: "https://example.com/doc?%FF=unknown&safe=keep")!

    let sanitized = URLSanitizer.default.sanitize(input)

    #expect(sanitized == nil)
}

@Test func sanitizerPreservesSafeDuplicatesOrderAndEncodedDelimiters() {
    let input = URL(string: "https://example.com/doc?safe=keep&safe=keep&token=redacted&safe=one%26token%3Dvalue&&")!

    let sanitized = URLSanitizer.default.sanitize(input)

    #expect(sanitized?.absoluteString == "https://example.com/doc?safe=keep&safe=keep&safe=one%26token%3Dvalue")
}

@Test func sanitizerRemovesSemicolonBracketDotDigitConcatenatedAndMatrixSecrets() {
    let input = URL(
        string: "https://example.com/app;jsessionid=SECRET123/doc?safe=1;token=SECRET&auth.token=SECRET&user[password]=SECRET&token1=SECRET&accesstoken=SECRET&sig=SECRET&sid=SECRET&otp=123456&nonce=abc&keep=ok"
    )!

    let sanitized = URLSanitizer.default.sanitize(input)

    #expect(sanitized?.absoluteString == "https://example.com/app/doc?safe=1&keep=ok")
}

@Test func sanitizerRecursivelySanitizesNestedRedirectURLsAndStripsNonHTTPCredentials() {
    let nested = URL(
        string: "https://sso.example.com/login?redirect=https%3A%2F%2Fapp.example.com%2Fcb%3Faccess_token%3DTOPSECRET%26page%3D2&view=compact"
    )!
    let sanitizedNested = URLSanitizer.default.sanitize(nested)
    #expect(sanitizedNested != nil)
    #expect(!(sanitizedNested?.absoluteString.contains("TOPSECRET") ?? true))
    #expect(sanitizedNested?.absoluteString.contains("page%3D2") == true)
    #expect(sanitizedNested?.absoluteString.contains("view=compact") == true)

    let ftp = URL(string: "ftp://alice:hunter2@files.example.com/report.pdf")!
    let sanitizedFTP = URLSanitizer.default.sanitize(ftp)
    #expect(sanitizedFTP?.absoluteString == "ftp://files.example.com/report.pdf")
}
