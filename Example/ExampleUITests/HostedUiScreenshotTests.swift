import XCTest

/// Real Example app + public SDK + synthetic parent-owned HTTP fixture.
/// Snapshot tests do not open a camera; the standard flow uses DEBUG generated frames.
/// Run on a regular iPhone simulator and an iPhone SE simulator for compact-width evidence.
@MainActor
final class HostedUiScreenshotTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func button(_ label: String, in app: XCUIApplication) -> XCUIElement {
        let element = app.buttons[label].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 20), "Missing button: \(label)\n\(app.debugDescription)")
        let ready = NSPredicate(format: "hittable == true AND enabled == true")
        expectation(for: ready, evaluatedWith: element)
        waitForExpectations(timeout: 20)
        return element
    }

    private func capture(_ scene: String, scheme: String, datePicker: Bool = false) {
        let app = XCUIApplication()
        app.launchArguments = [
            "-IdentifiedExampleBaseURL", "http://127.0.0.1:8341",
            "-IdentifiedExampleToken", scene == "documents" ? "ui-documents-upload" : "ui-\(scene)",
            "-IdentifiedExampleAutostart", "YES",
            "-IdentifiedExampleAppearance", scheme,
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        app.launch()
        defer { app.terminate() }
        if scene == "entry" || scene == "consent" {
            let begin = button("Get started", in: app)
            if scene == "consent" { begin.tap() }
        } else if scene != "status" {
            button("Continue", in: app).tap()
            let next = button(scene == "checklist" ? "Photograph front of ID" : "Continue", in: app)
            if scene != "checklist" { next.tap() }
        }
        let titles = [
            "entry": "Verify your identity", "consent": "Before you continue",
            "checklist": "Verify your identity", "name": "Your name", "id": "Your ID details",
            "documents": "Capture the front of the ID", "selfie": "Let’s make sure it’s you",
            "address": "Proof of address", "review": "Check your information", "status": "You’ve completed the form"
        ]
        let heading = scene == "entry"
            ? app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", titles[scene]!)).firstMatch
            : scene == "id" ? idDetailsTitle(in: app) : app.staticTexts[titles[scene]!].firstMatch
        XCTAssertTrue(heading.waitForExistence(timeout: 20),
                      "Scene \(scene) not rendered\n\(app.debugDescription)")
        XCTAssertFalse(app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "STEP [0-9]+ OF [0-9]+")).firstMatch.exists)
        if scene == "consent" {
            XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "We collect")).firstMatch.exists)
            XCTAssertFalse(app.staticTexts["Human review"].exists)
            XCTAssertTrue(app.buttons["Read the full privacy details"].exists)
            XCTAssertFalse(app.buttons["Accept and continue"].isEnabled)
        }
        if scene == "review" {
            XCTAssertTrue(app.staticTexts["Make sure everything is right before you submit."].exists)
            XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "2 Jan 1990")).firstMatch.exists)
            XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "Ghana Card")).firstMatch.exists)
            XCTAssertTrue(app.staticTexts["Step 5 of 5"].exists)
            XCTAssertFalse(app.staticTexts["STEP 5 OF 5"].exists)
            _ = button("Submit", in: app)
        }
        if scene == "documents" {
            XCTAssertTrue(app.staticTexts["Make sure the ID is clear, easy to read, in colour, and fits completely within the frame."].exists)
            let tips = button("Tips for a good photo", in: app)
            XCTAssertEqual(tips.value as? String, "Collapsed")
            tips.tap()
            XCTAssertEqual(tips.value as? String, "Expanded")
            XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label BEGINSWITH %@", "Rest it on a dark, plain surface")).firstMatch.exists)
            tips.tap()
            XCTAssertTrue(app.staticTexts["Step 3 of 5"].exists)
            XCTAssertFalse(app.staticTexts["STEP 3 OF 5"].exists)
        }
        if scene == "status" { _ = button("Return to Test business", in: app) } // manual review hands back, as on the web
        if datePicker {
            let trigger = app.buttons["Date of birth"].firstMatch
            if trigger.waitForExistence(timeout: 3) {
                button("Date of birth", in: app).tap()
            } else {
                // Compatibility with the original compact inline native control.
                let inline = app.datePickers.firstMatch
                XCTAssertTrue(inline.waitForExistence(timeout: 10))
                inline.tap()
            }
            let opened = app.datePickers.firstMatch
            XCTAssertTrue(opened.waitForExistence(timeout: 10), "Native DOB picker did not open\n\(app.debugDescription)")
            let populated = NSPredicate { _, _ in
                opened.exists && opened.isHittable && !opened.frame.isEmpty && opened.descendants(matching: .any).count > 0
            }
            expectation(for: populated, evaluatedWith: opened)
            waitForExpectations(timeout: 10)
        }
        // XCUITest waits for app quiescence; capture the entire native display, including chrome.
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "\(scheme)-\(scene)\(datePicker ? "-datepicker" : "").png"
        attachment.lifetime = .keepAlways
        add(attachment)
        if scene == "documents" || scene == "selfie" {
            XCTAssertEqual(app.buttons["Upload an ID photo"].exists, scene == "documents")
            _ = scrollToButton(scene == "documents" ? "Take ID photo" : "Get started", in: app)
        }
    }
    private func scrollToButton(_ label: String, in app: XCUIApplication) -> XCUIElement {
        let element = app.buttons[label].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 20), "Missing button: \(label)")
        // Consent is long; bound scrolling rather than waiting on an offscreen checkbox.
        for _ in 0..<16 {
            if element.isHittable { return element }
            app.swipeUp()
        }
        XCTFail("Could not scroll to \(label)\n\(app.debugDescription)")
        return element
    }

    private func enterName(_ value: String, label: String, in app: XCUIApplication) {
        let field = app.textFields[label].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 20), "Missing field: \(label)")
        field.tap()
        field.typeText(value)
    }

    private func attachFlowImage(_ name: String) {
        let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        image.name = "flow-standard-\(name).png"
        image.lifetime = .keepAlways
        add(image)
    }

    private func attachScanningIfVisible(in app: XCUIApplication, name: String) {
        let titles = ["Scanning your selfie", "Matching your face to your ID", "Submitting your information", "Checking your details", "Almost done"]
        let scanning = app.staticTexts.matching(NSCompoundPredicate(orPredicateWithSubpredicates:
            titles.map { NSPredicate(format: "label CONTAINS %@", $0) }
        )).firstMatch
        if scanning.exists && scanning.isHittable { attachFlowImage(name) }
    }

    private func captureGeneratedCard(_ side: String, in app: XCUIApplication, retryUpload: Bool = false) {
        let action = "Continue"
        let preview = app.buttons[action].firstMatch
        // Give autocapture the first opportunity. If it wins while waiting for the shutter,
        // accept the preview too; never wait for a shutter that has already disappeared.
        if !preview.waitForExistence(timeout: 4) {
            let ready = app.buttons.matching(NSPredicate(
                format: "(label == %@ OR label == %@) AND enabled == true",
                action, "Capture \(side)"
            )).firstMatch
            XCTAssertTrue(ready.waitForExistence(timeout: 15), "No capture or preview\n\(app.debugDescription)")
            if !preview.exists {
                let shutter = app.buttons["Capture \(side)"].firstMatch
                if shutter.exists && shutter.isHittable && shutter.isEnabled { shutter.tap() }
            }
        }
        XCTAssertFalse(app.buttons["Take ID photo"].isHittable)
        let usePhoto = button(action, in: app)
        let title = side == "Front of ID" ? "Capture the front of the ID" : "Now capture the back of the ID"
        XCTAssertTrue(app.staticTexts[title].exists)
        attachFlowImage(side == "Front of ID" ? "card-front-preview" : "card-back-preview")
        usePhoto.tap()
        if retryUpload {
            XCTAssertTrue(app.staticTexts["Synthetic upload response lost"].waitForExistence(timeout: 20))
            button("Retry upload", in: app).tap()
        }
    }

    /// Exercises UI navigation, metadata, generated capture, HTTP uploads, submit and host callback.
    /// This validates the SDK/fixture contract, not a real identity or biometric provider.
    func test_manualReviewReasonIsInsideTimeline() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-IdentifiedExampleBaseURL", "http://127.0.0.1:8341",
            "-IdentifiedExampleToken", "ui-status-mismatch", "-IdentifiedExampleAutostart", "YES",
            "-IdentifiedExampleAppearance", "light", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        app.launch()
        defer { app.terminate() }
        let row = app.descendants(matching: .any)["identified.status.review"].firstMatch
        XCTAssertTrue(app.staticTexts["You’ve completed the form"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["A person at Test business is taking a look. Most reviews finish within a few hours. No action is required unless we contact you."].exists)
        XCTAssertTrue(row.waitForExistence(timeout: 20))
        XCTAssertFalse(app.staticTexts["ID checked with NIA"].exists)
        XCTAssertTrue(row.staticTexts["Review by Test business"].exists)
        XCTAssertTrue(row.staticTexts["In progress"].exists)
        XCTAssertTrue(row.staticTexts["Document type mismatch"].exists)
        XCTAssertTrue(row.staticTexts["Selected: Ghana Card"].exists)
        XCTAssertTrue(row.staticTexts["Detected: Driver's License"].exists)
        XCTAssertFalse(app.staticTexts["REVIEW CHECK"].exists)
        attachFlowImage("status-review-reason")
    }

    func test_ghanaPinCameraFillsOnlyTheFieldFromAFrame() async throws {
        let (app, token) = openGhanaPinDetails(printedPin: true)
        defer { app.terminate() }
        let field = app.textFields["Ghana Card PIN"].firstMatch
        XCTAssertEqual(field.value as? String, "GHA-123456789-0")
        button("Scan Ghana Card PIN", in: app).tap()

        let filled = app.staticTexts["PIN filled. Check it against your card."].firstMatch
        XCTAssertTrue(filled.waitForExistence(timeout: 12))
        XCTAssertEqual(field.value as? String, "GHA-234567890-1")
        XCTAssertFalse(app.buttons["Close camera"].firstMatch.exists)
        let record = try await fixtureRecord(for: token)
        XCTAssertNil(record.metadata.idNumber)
        XCTAssertTrue(record.uploads.isEmpty)
        XCTAssertFalse(record.submitted)
    }

    func test_ghanaPinCameraShowsFlipCueAndDelaysManualRead() {
        let (app, _) = openGhanaPinDetails(printedPin: false)
        defer { app.terminate() }
        button("Scan Ghana Card PIN", in: app).tap()

        let cue = app.staticTexts["Flip to the side with your GHA number."].firstMatch
        let readPin = app.buttons["Read PIN"].firstMatch
        XCTAssertTrue(cue.exists)
        XCTAssertFalse(readPin.exists)
        attachFlowImage("ghana-pin-flip-guide")
        XCTAssertTrue(readPin.waitForExistence(timeout: 12))
        XCTAssertFalse(cue.exists)
        readPin.tap()
        XCTAssertTrue(app.staticTexts["No personal PIN found. Try again or type it in."].firstMatch.waitForExistence(timeout: 10))
        button("Close camera", in: app).tap()
        let field = app.textFields["Ghana Card PIN"].firstMatch
        XCTAssertEqual(field.value as? String, "GHA-123456789-0")
        XCTAssertFalse(readPin.exists)
    }

    private func openGhanaPinDetails(printedPin: Bool) -> (XCUIApplication, String) {
        let token = "ui-flow-standard-direct-id-only-ghana-pin-\(UUID().uuidString)"
        let app = XCUIApplication()
        app.launchArguments = [
            "-IdentifiedExampleBaseURL", "http://127.0.0.1:8341",
            "-IdentifiedExampleToken", token, "-IdentifiedExampleAutostart", "YES",
            "-IdentifiedFixtureCamera", "YES", "-IdentifiedFixtureGhanaPin", printedPin ? "YES" : "NO",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
        ]
        app.launch()
        let start = app.buttons.matching(NSPredicate(
            format: "label IN %@", ["Get started", "I agree"]
        )).firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 20), app.debugDescription)
        if start.label == "Get started" { start.tap() }
        scrollToButton("I agree", in: app).tap()
        button("Accept and continue", in: app).tap()
        _ = button("Scan Ghana Card PIN", in: app)
        return (app, token)
    }

    func test_fullStandardFlow() async throws {
        try await runGeneratedStandardFlow(retry: false)
    }

    func test_interruptedCaptureRetries() async throws {
        try await runGeneratedStandardFlow(retry: true)
    }

    /// A non-Ghana-Card ID photographed with no card in view: two retakes are
    /// asked for, then the photo is kept and uploaded with card_not_detected.
    func test_cardlessIDPhotoIsRetakenThenSentForReview() async throws {
        let token = "ui-flow-standard-direct-cardless-\(UUID().uuidString)"
        let app = XCUIApplication()
        app.launchArguments = [
            "-IdentifiedExampleBaseURL", "http://127.0.0.1:8341",
            "-IdentifiedExampleToken", token, "-IdentifiedExampleAutostart", "YES",
            "-IdentifiedExampleAppearance", "light", "-IdentifiedFixtureCamera", "YES",
            "-IdentifiedFixtureNoCard", "YES",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        app.launch()
        defer { app.terminate() }
        button("Get started", in: app).tap()
        scrollToButton("I agree", in: app).tap()
        button("Accept and continue", in: app).tap()
        XCTAssertTrue(app.staticTexts["Your name"].firstMatch.waitForExistence(timeout: 20))
        enterName("Ama", label: "First name", in: app)
        enterName("Mensah", label: "Last name", in: app)
        button("Continue", in: app).tap()
        XCTAssertTrue(idDetailsTitle(in: app).waitForExistence(timeout: 20))
        button("Next", in: app).tap()
        for side in ["Front of ID", "Back of ID"] {
            for attempt in 1...3 {
                let shutter = app.buttons["Capture \(side)"].firstMatch
                XCTAssertTrue(shutter.waitForExistence(timeout: 20), "No shutter for \(side)\n\(app.debugDescription)")
                shutter.tap()
                let message = app.staticTexts["card_check.message"].firstMatch
                XCTAssertTrue(message.waitForExistence(timeout: 20), "No card check message\n\(app.debugDescription)")
                if attempt < 3 {
                    XCTAssertTrue(message.label.hasPrefix("We can’t see an ID card"), message.label)
                    XCTAssertFalse(app.buttons["Continue"].exists, "A card-less photo must not be kept before two retakes")
                    if side == "Front of ID" && attempt == 1 { attachFlowImage("cardless-retake") }
                    button("Retake photo", in: app).tap()
                } else {
                    XCTAssertTrue(message.label.hasPrefix("We still can’t see an ID card"), message.label)
                    if side == "Front of ID" { attachFlowImage("cardless-keep") }
                    button("Continue", in: app).tap()
                }
            }
        }
        XCTAssertTrue(app.staticTexts["Let’s make sure it’s you"].firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        let record = try await fixtureRecord(for: token)
        XCTAssertEqual(record.uploads, ["license_front", "license_back"])
        XCTAssertEqual(record.cardNotDetected, ["license_front", "license_back"])
    }

    func test_sessionLanguageUsesFrenchConsentAndCapture() async throws {
        let (app, token) = launchLanguageFixture(publishedCopy: true)
        defer { app.terminate() }
        XCTAssertTrue(app.staticTexts["Accueil Canada de Test business"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["Welcome details from Test business"].exists)
        button("Commencer", in: app).tap()
        XCTAssertTrue(app.staticTexts["Avant de continuer"].firstMatch.waitForExistence(timeout: 20))
        scrollToButton("Je donne mon accord", in: app).tap()
        button("Accepter et continuer", in: app).tap()
        XCTAssertTrue(app.staticTexts["Liste de Test business"].firstMatch.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["Checklist details from Test business"].exists)
        button("Continuer", in: app).tap() // checklist
        enterName("Ama", label: "Prénom", in: app)
        enterName("Mensah", label: "Nom de famille", in: app)
        button("Continuer", in: app).tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Renseignements de votre")).firstMatch.waitForExistence(timeout: 20)) // the Ghana Card names its card
        button("Suivant", in: app).tap() // valid prefilled DOB and ID
        XCTAssertTrue(app.buttons["Retour"].firstMatch.waitForExistence(timeout: 20))
        let record = try await fixtureRecord(for: token)
        XCTAssertEqual(record.consentVersion, "2026-11-23-native-fr-phone")
        XCTAssertTrue(record.uploads.isEmpty)
    }

    func test_switchingLanguageRequiresFreshAgreement() async throws {
        let (app, token) = launchLanguageFixture()
        defer { app.terminate() }
        button("Commencer", in: app).tap()
        scrollToButton("Je donne mon accord", in: app).tap()
        button("Retour", in: app).tap()
        scrollToButton("English", in: app).tap()
        button("Get started", in: app).tap()
        XCTAssertTrue(app.staticTexts["Before you continue"].firstMatch.waitForExistence(timeout: 20))
        let submit = app.buttons["Accept and continue"].firstMatch
        XCTAssertTrue(submit.waitForExistence(timeout: 20))
        XCTAssertFalse(submit.isEnabled)
        let before = try await fixtureRecord(for: token)
        XCTAssertNil(before.consentVersion)
        scrollToButton("I agree", in: app).tap()
        button("Accept and continue", in: app).tap()
        _ = button("Continue", in: app) // case created and checklist loaded
        let after = try await fixtureRecord(for: token)
        XCTAssertEqual(after.consentVersion, "2026-11-23-native-phone")
    }

    func test_publishedLanguageChoiceUsesBundledEnglishConsent() {
        let (app, _) = launchLanguageFixture(publishedCopy: true)
        defer { app.terminate() }
        button("identified.language", in: app).tap()
        let portuguese = Locale(identifier: "pt-BR").localizedString(forIdentifier: "pt-BR") ?? "pt-BR"
        button(portuguese, in: app).tap()
        XCTAssertTrue(app.staticTexts["Boas-vindas de Test business"].firstMatch.waitForExistence(timeout: 20))
        button("Get started", in: app).tap()
        XCTAssertTrue(app.staticTexts["Before you continue"].firstMatch.waitForExistence(timeout: 20))
    }

    func test_directIdIntakeResumesAtTheChecklistAfterReopening() async throws {
        let token = "ui-flow-standard-direct-id-only-\(UUID().uuidString)"
        let app = XCUIApplication()
        app.launchArguments = [
            "-IdentifiedExampleBaseURL", "http://127.0.0.1:8341",
            "-IdentifiedExampleToken", token, "-IdentifiedExampleAutostart", "YES",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
        ]
        app.launch()
        defer { app.terminate() }
        button("Get started", in: app).tap()
        scrollToButton("I agree", in: app).tap()
        button("Accept and continue", in: app).tap()
        XCTAssertTrue(idDetailsTitle(in: app).waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["Back"].exists)
        // No close button, as on the web; relaunching resumes the saved session.
        app.terminate()

        app.launch()
        button("Continue", in: app).tap()
        XCTAssertTrue(app.staticTexts["Just a few quick steps — it takes about a minute."].firstMatch.waitForExistence(timeout: 20))
        button("Continue", in: app).tap()
        XCTAssertTrue(idDetailsTitle(in: app).waitForExistence(timeout: 20))
        let record = try await fixtureRecord(for: token)
        XCTAssertEqual(record.consentVersion, "2026-11-23-native")
        XCTAssertTrue(record.uploads.isEmpty)
    }

    func test_passportIssuerResumesAndStateIdAddsTheBack() async throws {
        let token = "ui-flow-standard-direct-id-only-issuer-\(UUID().uuidString)"
        let app = XCUIApplication()
        app.launchArguments = [
            "-IdentifiedExampleBaseURL", "http://127.0.0.1:8341",
            "-IdentifiedExampleToken", token, "-IdentifiedExampleAutostart", "YES",
            "-IdentifiedFixtureCamera", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
        ]
        app.launch()
        defer { app.terminate() }
        button("Get started", in: app).tap()
        scrollToButton("I agree", in: app).tap()
        button("Accept and continue", in: app).tap()
        button("Next", in: app).tap()
        XCTAssertTrue(app.staticTexts["Select your passport issuer."].firstMatch.waitForExistence(timeout: 20))
        let before = try await fixtureRecord(for: token)
        XCTAssertNil(before.metadata.passportIssuer)
        button("Passport issuer", in: app).tap()
        XCTAssertTrue(app.buttons["Another issuer or I’m not sure"].exists)
        button("United Kingdom", in: app).tap()
        button("Next", in: app).tap()
        let cameraOrReview = app.buttons.matching(NSPredicate(
            format: "label IN %@", ["Capture Government ID", "Continue"]
        )).firstMatch
        XCTAssertTrue(cameraOrReview.waitForExistence(timeout: 20))
        let saved = try await fixtureRecord(for: token)
        XCTAssertEqual(saved.metadata.passportIssuer, "GBR")
        app.terminate()

        app.launch()
        button("Continue", in: app).tap()
        scrollToButton("Update ID details", in: app).tap()
        XCTAssertEqual(button("Passport issuer", in: app).value as? String, "United Kingdom")
        // The ID type is chosen on its own screen; Back from the details returns to it.
        button("Back", in: app).tap()
        button("State ID", in: app).tap()
        idDetailsNext(in: app).tap()
        XCTAssertFalse(app.buttons["Passport issuer"].exists)
        enterName("STATE0001", label: "Government ID number", in: app)
        idDetailsNext(in: app).tap()
        XCTAssertTrue(app.staticTexts["Back of ID"].firstMatch.waitForExistence(timeout: 20))
        let switched = try await fixtureRecord(for: token)
        XCTAssertEqual(switched.metadata.idType, "state_id")
        XCTAssertNil(switched.metadata.passportIssuer)
    }

    private func launchLanguageFixture(publishedCopy: Bool = false) -> (XCUIApplication, String) {
        let token = "ui-flow-standard-\(publishedCopy ? "copy-" : "")language-\(UUID().uuidString)"
        let app = XCUIApplication()
        app.launchArguments = [
            "-IdentifiedExampleBaseURL", "http://127.0.0.1:8341",
            "-IdentifiedExampleToken", token, "-IdentifiedExampleAutostart", "YES",
            "-IdentifiedExampleAppearance", "light", "-IdentifiedFixtureCamera", "YES",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
        ]
        app.launch()
        return (app, token)
    }

    /// The ID details button: "Next" in the SDK's own copy, "Continue" when the business
    /// has published its own wording.
    private func idDetailsNext(in app: XCUIApplication) -> XCUIElement {
        let element = app.buttons.matching(NSPredicate(format: "label IN %@", ["Next", "Continue"])).firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 20), "Missing ID details button\n\(app.debugDescription)")
        expectation(for: NSPredicate(format: "hittable == true AND enabled == true"), evaluatedWith: element)
        waitForExpectations(timeout: 20)
        return element
    }

    /// The ID details heading: "Your Ghana Card details" for a Ghana Card,
    /// "Your ID details" for any other ID.
    private func idDetailsTitle(in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label IN %@", ["Your ID details", "Your Ghana Card details"])).firstMatch
    }

    private func runGeneratedStandardFlow(retry: Bool) async throws {
        let token = "ui-flow-standard-\(retry ? "retry-" : "copy-direct-")\(UUID().uuidString)"
        let app = XCUIApplication()
        app.launchArguments = [
            "-IdentifiedExampleBaseURL", "http://127.0.0.1:8341",
            "-IdentifiedExampleToken", token, "-IdentifiedExampleAutostart", "YES",
            "-IdentifiedExampleAppearance", "light", "-IdentifiedFixtureCamera", "YES",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        app.launch()
        defer { app.terminate() }
        if !retry {
            XCTAssertTrue(app.staticTexts["Welcome from Test business"].firstMatch.waitForExistence(timeout: 20))
        }
        button("Get started", in: app).tap()
        attachFlowImage("consent")
        scrollToButton("I agree", in: app).tap()
        button("Accept and continue", in: app).tap()
        if retry { button("Continue", in: app).tap() } // the default flow uses the checklist
        XCTAssertTrue(app.staticTexts["Your name"].firstMatch.waitForExistence(timeout: 20))
        enterName("Ama", label: "First name", in: app)
        enterName("Mensah", label: "Last name", in: app)
        button("Continue", in: app).tap()
        XCTAssertTrue(idDetailsTitle(in: app).waitForExistence(timeout: 20))
        button("Next", in: app).tap() // valid synthetic DOB and Ghana PIN are prefilled
        captureGeneratedCard("Front of ID", in: app, retryUpload: retry)
        captureGeneratedCard("Back of ID", in: app)
        XCTAssertTrue(app.staticTexts["Let’s make sure it’s you"].firstMatch.waitForExistence(timeout: 20))
        let replay = button("Replay guide", in: app)
        replay.tap()
        attachFlowImage("selfie-pose-guide")
        button("Get started", in: app).tap()
        // Fixture frames run with an unavailable face detector, as when the web face model fails.
        // Waiting for its button observes the actual fallback, rather than assuming a fixed delay.
        let startLiveness = button("Start liveness check", in: app)
        attachFlowImage("selfie-live")
        startLiveness.tap()
        let useSelfie = button("Continue", in: app) // wait includes the six-second capture
        let retakeSelfie = button("Try again", in: app)
        XCTAssertEqual(useSelfie.frame.width, retakeSelfie.frame.width, accuracy: 1)
        XCTAssertLessThan(useSelfie.frame.midY, retakeSelfie.frame.midY)
        let capturedTitle = app.staticTexts["You're submitting"].firstMatch
        XCTAssertTrue(capturedTitle.exists)
        XCTAssertEqual(capturedTitle.frame.midX, useSelfie.frame.midX, accuracy: 2)
        attachFlowImage("selfie-preview")
        useSelfie.tap()
        if retry {
            XCTAssertTrue(app.staticTexts["Synthetic upload response lost"].waitForExistence(timeout: 20))
            button("Retry upload", in: app).tap()
            XCTAssertTrue(app.staticTexts["Synthetic biometric service unavailable"].waitForExistence(timeout: 20))
            button("Retry upload", in: app).tap()
        }
        attachScanningIfVisible(in: app, name: "selfie-scanning")
        XCTAssertTrue(app.staticTexts["Check your information"].firstMatch.waitForExistence(timeout: 20))
        _ = button("Edit name", in: app)
        button("Edit ID details", in: app).tap()
        XCTAssertTrue(idDetailsTitle(in: app).waitForExistence(timeout: 20))
        idDetailsNext(in: app).tap() // The edit saves back to Review.
        XCTAssertTrue(app.staticTexts["Check your information"].firstMatch.waitForExistence(timeout: 20))
        for key in ["license_front", "license_back", "selfie"] {
            XCTAssertTrue(app.images["identified.review.thumbnail.\(key)"].waitForExistence(timeout: 20), app.debugDescription)
        }
        let submit = button("Submit", in: app)
        attachFlowImage("review-accepted-captures")
        submit.tap()
        attachScanningIfVisible(in: app, name: "submit-scanning")
        let statusTitle = retry ? "You’ve completed the form" : "Manual review required"
        XCTAssertTrue(app.staticTexts[statusTitle].firstMatch.waitForExistence(timeout: 30))
        if !retry { XCTAssertTrue(app.staticTexts["Submitted to Test business"].exists) }
        attachFlowImage("status")
        button("Return to Test business", in: app).tap() // manual review hands back, as on the web
        let callback = app.staticTexts.matching(NSPredicate(
            format: "label CONTAINS %@ AND label CONTAINS %@",
            "completed(caseId:", "manual_review"
        )).firstMatch
        XCTAssertTrue(callback.waitForExistence(timeout: 20), "Missing completed host callback\n\(app.debugDescription)")

        let record = try await fixtureRecord(for: token)
        XCTAssertEqual(record.uploads, ["license_front", "license_back", "selfie:left", "selfie:right", "selfie:center"])
        if retry {
            let attempts = try XCTUnwrap(record.uploadAttempts)
            XCTAssertEqual(attempts.map(\.slot), [
                "license_front", "license_front", "license_back", "selfie:left", "selfie:right", "selfie:right", "selfie:center"
            ])
            XCTAssertEqual(Set(attempts.map(\.id)).count, 5)
            XCTAssertEqual(attempts.first?.id, attempts.dropFirst().first?.id)
            let right = attempts.filter { $0.slot == "selfie:right" }
            XCTAssertEqual(right.first?.id, right.last?.id)
            XCTAssertEqual(record.biometricAttempts, 2)
        }
        XCTAssertTrue(record.submitted)
        XCTAssertEqual(record.metadata.firstName, "Ama")
        XCTAssertEqual(record.metadata.lastName, "Mensah")
    }

    func test_requiredPhoneReachesReviewAfterCodeVerification() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-IdentifiedExampleBaseURL", "http://127.0.0.1:8341",
            "-IdentifiedExampleToken", "ui-phone-\(UUID().uuidString)",
            "-IdentifiedExampleAutostart", "YES", "-IdentifiedExampleAppearance", "dark",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        app.launch()
        defer { app.terminate() }
        button("Continue", in: app).tap()
        button("Continue", in: app).tap()
        XCTAssertTrue(app.staticTexts["Confirm your phone number"].firstMatch.waitForExistence(timeout: 20))
        let send = app.buttons["Send code"].firstMatch
        XCTAssertTrue(send.exists)
        XCTAssertFalse(send.isEnabled)
        enterName("+233200000000", label: "Phone number", in: app)
        button("Send code", in: app).tap()
        enterName("123456", label: "Six-digit code", in: app)
        button("Verify phone", in: app).tap()
        XCTAssertTrue(app.staticTexts["Check your information"].firstMatch.waitForExistence(timeout: 20))
        _ = button("Submit", in: app)
    }

    func test_optionalInstallationRecognitionCanBeWithdrawn() {
        exerciseOptionalPrivacyChoice(
            fixture: "installation", identifier: "identified-installation-opt-in",
            withdraw: "Remove app recognition", confirmation: "App recognition is off for this verification."
        )
    }

    func test_optionalWatchlistMonitoringCanBeWithdrawn() {
        exerciseOptionalPrivacyChoice(
            fixture: "monitoring", identifier: "identified-monitoring-opt-in",
            withdraw: "Withdraw watchlist monitoring consent", confirmation: "Watchlist monitoring is off for this verification."
        )
    }

    private func exerciseOptionalPrivacyChoice(fixture: String, identifier: String, withdraw: String, confirmation: String) {
        let app = XCUIApplication()
        app.launchArguments = [
            "-IdentifiedExampleBaseURL", "http://127.0.0.1:8341",
            "-IdentifiedExampleToken", "ui-flow-standard-\(fixture)-\(UUID().uuidString)",
            "-IdentifiedExampleAutostart", "YES", "-IdentifiedExampleAppearance", "dark",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US"
        ]
        app.launch()
        defer { app.terminate() }
        button("Get started", in: app).tap()
        let choice = app.buttons[identifier]
        let scroll = app.scrollViews.firstMatch
        for _ in 0..<16 {
            if choice.exists && choice.isHittable && scroll.frame.insetBy(dx: 0, dy: 12).contains(choice.frame) { break }
            scroll.swipeUp()
        }
        XCTAssertTrue(choice.exists && choice.isHittable)
        XCTAssertFalse(choice.isSelected)
        choice.tap()
        XCTAssertTrue(choice.isSelected, "The checkbox must record the optional choice before consent")
        scrollToButton("I agree", in: app).tap()
        button("Accept and continue", in: app).tap()
        scrollToButton(withdraw, in: app).tap()
        XCTAssertTrue(app.staticTexts[confirmation].waitForExistence(timeout: 20),
                      app.debugDescription)
        _ = button("Continue", in: app)
    }

    private func fixtureRecord(for token: String) async throws -> StandardFlowRecord {
        var request = URLRequest(url: URL(string: "http://127.0.0.1:8341/__fixture__/\(token)")!)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.timeoutInterval = 15
        let (data, response) = try await URLSession.shared.data(for: request)
        XCTAssertEqual(try XCTUnwrap(response as? HTTPURLResponse).statusCode, 200)
        return try JSONDecoder().decode(StandardFlowRecord.self, from: data)
    }

    private struct StandardFlowRecord: Decodable {
        let uploads: [String]
        let submitted: Bool
        let metadata: Metadata

        let uploadAttempts: [UploadAttempt]?
        let biometricAttempts: Int?
        let consentVersion: String?
        let cardNotDetected: [String]?

        enum CodingKeys: String, CodingKey {
            case uploads, submitted, metadata
            case cardNotDetected = "card_not_detected"
            case uploadAttempts = "upload_attempts"
            case biometricAttempts = "biometric_attempts"
            case consentVersion = "consent_version"
        }

        struct UploadAttempt: Decodable {
            let slot: String
            let id: UUID
        }

        struct Metadata: Decodable {
            let firstName: String
            let lastName: String
            let idType: String?
            let idNumber: String?
            let passportIssuer: String?
            enum CodingKeys: String, CodingKey {
                case firstName = "first_name", lastName = "last_name"
                case idType = "id_type", idNumber = "id_number", passportIssuer = "passport_issuer"
            }
        }
    }

    func test_frontLiveCameraKeepsTipsAboveTheShutter() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-IdentifiedExampleBaseURL", "http://127.0.0.1:8341",
            "-IdentifiedExampleToken", "ui-documents", "-IdentifiedExampleAutostart", "YES",
            "-IdentifiedFixtureCamera", "YES", "-IdentifiedExampleAppearance", "light",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
        ]
        app.launch()
        defer { app.terminate() }
        button("Continue", in: app).tap()
        button("Photograph front of ID", in: app).tap()
        let shutter = button("Capture Front of ID", in: app)
        let tips = button("Tips for a good photo", in: app)
        XCTAssertLessThan(tips.frame.midY, shutter.frame.minY)
        XCTAssertFalse(app.staticTexts["Fit the card inside the corners"].exists)
        XCTAssertTrue(app.staticTexts["Capture the front of the ID"].exists)
        attachFlowImage("live-id-front-camera")
    }

    func test_checklistPhotographsNextIDSideInOneTap() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-IdentifiedExampleBaseURL", "http://127.0.0.1:8341",
            "-IdentifiedExampleToken", "ui-documents-back", "-IdentifiedExampleAutostart", "YES",
            "-IdentifiedFixtureCamera", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
        ]
        app.launch()
        defer { app.terminate() }
        button("Continue", in: app).tap()
        button("Photograph back of ID", in: app).tap()
        // The generated card can reach review before XCTest sees the shutter.
        let viewfinderOrReview = app.buttons.matching(NSPredicate(
            format: "label IN %@", ["Capture Back of ID", "Continue"]
        )).firstMatch
        XCTAssertTrue(viewfinderOrReview.waitForExistence(timeout: 20))
        let shutter = app.buttons["Capture Back of ID"].firstMatch
        if shutter.exists {
            XCTAssertFalse(app.staticTexts["Fit the card inside the corners"].exists)
            XCTAssertTrue(app.staticTexts["Make sure the ID is clear, easy to read, in colour, and fits completely within the frame."].exists)
            attachFlowImage("live-id-camera")
        }
        XCTAssertFalse(app.buttons["Take ID photo"].isHittable)
        button("Back", in: app).tap()
        button("Open camera", in: app).tap()
        let previewTitle = app.buttons["Continue"].firstMatch
        if !previewTitle.waitForExistence(timeout: 4) {
            let reopenedShutter = app.buttons["Capture Back of ID"].firstMatch
            let captureOrPreview = app.buttons.matching(NSPredicate(
                format: "(label == %@ OR label == %@) AND enabled == true", "Capture Back of ID", "Continue"
            )).firstMatch
            XCTAssertTrue(captureOrPreview.waitForExistence(timeout: 15), app.debugDescription)
            if !previewTitle.exists, reopenedShutter.exists && reopenedShutter.isHittable && reopenedShutter.isEnabled {
                reopenedShutter.tap()
            }
        }
        XCTAssertTrue(previewTitle.waitForExistence(timeout: 20), app.debugDescription)
        _ = button("Continue", in: app)
        attachFlowImage("card-reopened-preview")
    }

    func test_publishedIdPhotoUploadOpensSystemFilePicker() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-IdentifiedExampleBaseURL", "http://127.0.0.1:8341",
            "-IdentifiedExampleToken", "ui-documents-upload", "-IdentifiedExampleAutostart", "YES",
            "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
        ]
        app.launch()
        defer { app.terminate() }
        button("Continue", in: app).tap()
        button("Continue", in: app).tap()
        scrollToButton("Upload an ID photo", in: app).tap()
        let pickerChrome = app.buttons.matching(NSPredicate(format: "label IN %@", ["Browse", "Cancel"])).firstMatch
        XCTAssertTrue(pickerChrome.waitForExistence(timeout: 10), app.debugDescription)
    }

    func test_light_id_datepicker() { capture("id", scheme: "light", datePicker: true) }
    func test_dark_id_datepicker() { capture("id", scheme: "dark", datePicker: true) }
    func test_light_entry() { capture("entry", scheme: "light") }
    func test_light_consent() { capture("consent", scheme: "light") }
    func test_light_checklist() { capture("checklist", scheme: "light") }
    func test_light_name() { capture("name", scheme: "light") }
    func test_light_id() { capture("id", scheme: "light") }
    func test_light_documents() { capture("documents", scheme: "light") }
    func test_light_selfie() { capture("selfie", scheme: "light") }
    func test_light_address() { capture("address", scheme: "light") }
    func test_light_review() { capture("review", scheme: "light") }
    func test_light_status() { capture("status", scheme: "light") }
    func test_dark_entry() { capture("entry", scheme: "dark") }
    func test_dark_consent() { capture("consent", scheme: "dark") }
    func test_dark_checklist() { capture("checklist", scheme: "dark") }
    func test_dark_name() { capture("name", scheme: "dark") }
    func test_dark_id() { capture("id", scheme: "dark") }
    func test_dark_documents() { capture("documents", scheme: "dark") }
    func test_dark_selfie() { capture("selfie", scheme: "dark") }
    func test_dark_address() { capture("address", scheme: "dark") }
    func test_dark_review() { capture("review", scheme: "dark") }
    func test_dark_status() { capture("status", scheme: "dark") }
}
