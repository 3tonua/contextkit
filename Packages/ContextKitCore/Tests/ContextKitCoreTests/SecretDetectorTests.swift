import XCTest
@testable import ContextKitCore

final class SecretDetectorTests: XCTestCase {
    func testMasksProviderKeysWithoutEchoingThem() {
        let text = """
        aws \(FixtureSupport.Secrets.aws)
        gh \(FixtureSupport.Secrets.github)
        \(FixtureSupport.Secrets.privateKey)
        """
        let result = SecretDetector.scanAndMask(text, autoMask: true)
        for secret in FixtureSupport.Secrets.all {
            XCTAssertFalse(result.text.contains(secret), "masked text still contains a synthetic secret")
        }
        XCTAssertTrue(result.findings.contains { $0.kind == "AWS access key" && $0.masked })
        XCTAssertTrue(result.findings.contains { $0.kind == "Private key" && $0.masked })
        XCTAssertFalse(result.findings.contains { $0.kind.contains(FixtureSupport.Secrets.aws) })
    }

    func testUnmaskedHighRiskIsDetected() {
        let findings = SecretDetector.scan("Authorization: Bearer \(FixtureSupport.Secrets.github)")
        XCTAssertTrue(findings.contains { $0.risk == .high && !$0.masked })
    }

    func testSecretPaths() {
        XCTAssertTrue(SecretPathRules.isSecretPath(name: ".env", relativePath: ".env"))
        XCTAssertTrue(SecretPathRules.isSecretPath(name: ".env.local", relativePath: "config/.env.local"))
        XCTAssertTrue(SecretPathRules.isSecretPath(name: "id_ed25519", relativePath: "id_ed25519"))
        XCTAssertFalse(SecretPathRules.isSecretPath(name: "README.md", relativePath: "README.md"))
    }
}
