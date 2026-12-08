#if os(iOS)
import Foundation
import MonitorPresentation
import MonitorUI
import Observation
import OpenCineHostedAccessibility
import SwiftUI
import UIKit
import XCTest

/// Run in a bilingual app host that includes this file and its main-bundle catalog.
/// The package-only runner has no app catalog and cannot exercise this contract.
@MainActor
final class MonitorLocalizationDataBoundaryTests: XCTestCase {
    func testSettingsPhaseIdentityIsVerbatimUnlessExplicitlyLocalized() async throws {
        guard let path = Bundle.main.path(forResource: "zh-Hans", ofType: "lproj") else {
            throw XCTSkip("Requires a bilingual app host with the main-bundle zh-Hans catalog")
        }
        let chinese = try XCTUnwrap(Bundle(path: path))
        XCTAssertEqual(chinese.localizedString(forKey: "Continue", value: nil, table: nil), "\u{7ee7}\u{7eed}")
        let runtime = await HostedAccessibility.awaitRuntime()
        try XCTSkipUnless(runtime, "The native hosted accessibility runtime must be active")
        for localizes in [false, true] {
            let content = MonitorSettingsPage(
                safeArea: .init(), brand: "SIMULATED", selection: .constant(.link), tabs: [.link],
                isLive: true, phaseLabel: "Continue", localizesPhase: localizes,
                onClose: {}, disconnect: {}) { _ in
                    MonitorConnectionSettings(transport: "SIMULATED", transportHelp: "",
                        phase: "Continue", phaseHelp: "", localizesPhase: localizes)
                }
                .environment(\.locale, Locale(identifier: "zh-Hans"))
            let host = UIHostingController(rootView: content)
            let window: UIWindow
            if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
                window = UIWindow(windowScene: scene)
                window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
            } else {
                window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
            }
            window.rootViewController = host
            window.makeKeyAndVisible()
            host.view.frame = window.bounds
            defer { window.isHidden = true; window.rootViewController = nil }
            let expected = localizes ? "\u{7ee7}\u{7eed}" : "Continue"
            let visible = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                MainActor.assumeIsolated {
                    host.view.layoutIfNeeded()
                    let leaves = HostedAccessibility.leaves(in: host.view)
                    return ["monitor.settings.phase", "monitor.connection.phase"].allSatisfy { identifier in
                        leaves.contains { HostedAccessibility.identifier($0) == identifier && $0.accessibilityLabel == expected }
                    }
                }
            }, object: nil)
            let result = await XCTWaiter.fulfillment(of: [visible], timeout: 20)
            let labels = HostedAccessibility.leaves(in: host.view).map {
                "\(HostedAccessibility.identifier($0) ?? "unidentified"): \($0.accessibilityLabel ?? "")"
            }
            XCTAssertEqual(result, .completed, "Both phase fields must preserve their declared data boundary: \(labels)")
        }
    }

    func testChineseLocaleTranslatesActionsButNotCameraNamesNetworksOrOptions() async throws {
        guard let path = Bundle.main.path(forResource: "zh-Hans", ofType: "lproj") else {
            throw XCTSkip("Requires a bilingual app host with the main-bundle zh-Hans catalog")
        }
        let chinese = try XCTUnwrap(Bundle(path: path))
        XCTAssertEqual(chinese.localizedString(forKey: "Continue", value: nil, table: nil), "\u{7ee7}\u{7eed}")
        let runtime = await HostedAccessibility.awaitRuntime()
        try XCTSkipUnless(runtime, "The native hosted accessibility runtime must be active")

        let probe = LocalizationBoundaryProbe()
        let content = LocalizationBoundaryContent(probe: probe)
            .environment(\.locale, Locale(identifier: "zh-Hans"))
        let host = UIHostingController(rootView: content)
        let window: UIWindow
        if let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first {
            window = UIWindow(windowScene: scene)
            window.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        } else {
            window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        }
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.frame = window.bounds
        defer { window.isHidden = true; window.rootViewController = nil }

        func leaves() -> [NSObject] {
            host.view.setNeedsLayout()
            host.view.layoutIfNeeded()
            return HostedAccessibility.leaves(in: host.view)
        }
        let rendered = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            MainActor.assumeIsolated {
                let values = leaves()
                return values.contains { $0.accessibilityLabel == "\u{7ee7}\u{7eed}" }
                    && values.contains { HostedAccessibility.identifier($0) == "localization.raw.value" }
                    && values.contains { HostedAccessibility.identifier($0) == "localization.pairing.identity" }
            }
        }, object: nil)
        let result = await XCTWaiter.fulfillment(of: [rendered], timeout: 20)
        let elements = leaves()
        XCTAssertEqual(result, .completed, "Visible labels: \(elements.compactMap(\.accessibilityLabel))")

        let cameraName = try XCTUnwrap(elements.first {
            HostedAccessibility.identifier($0) == "monitor.settings.row.title"
                && $0.accessibilityLabel == "Continue"
        })
        XCTAssertEqual(cameraName.accessibilityLabel, "Continue")
        let rawValue = try XCTUnwrap(elements.first {
            HostedAccessibility.identifier($0) == "localization.raw.value"
        })
        XCTAssertEqual(rawValue.accessibilityLabel, "Continue")
        let pairingIdentity = try XCTUnwrap(elements.first {
            HostedAccessibility.identifier($0) == "localization.pairing.identity"
        })
        XCTAssertTrue(pairingIdentity.accessibilityLabel?.contains("Continue") == true)
        XCTAssertFalse(pairingIdentity.accessibilityLabel?.contains("\u{7ee7}\u{7eed}") == true)
        let option = try XCTUnwrap(elements.first {
            $0.accessibilityLabel == "Continue" && $0.accessibilityTraits.contains(.button)
        })
        let selected = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            MainActor.assumeIsolated { probe.selection == "Continue" && probe.feedback == 1 }
        }, object: nil)
        XCTAssertTrue(option.accessibilityActivate())
        let selectionResult = await XCTWaiter.fulfillment(of: [selected], timeout: 5)
        XCTAssertEqual(selectionResult, .completed)
        XCTAssertEqual(probe.selection, "Continue")
        XCTAssertEqual(probe.feedback, 1)

        let action = try XCTUnwrap(elements.first {
            HostedAccessibility.identifier($0) == "localization.semantic.continue"
        })
        XCTAssertEqual(action.accessibilityLabel, "\u{7ee7}\u{7eed}")
        let activated = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            MainActor.assumeIsolated { probe.actions == 1 }
        }, object: nil)
        XCTAssertTrue(action.accessibilityActivate())
        let actionResult = await XCTWaiter.fulfillment(of: [activated], timeout: 5)
        XCTAssertEqual(actionResult, .completed)
        XCTAssertEqual(probe.actions, 1)
    }
}

@MainActor @Observable
private final class LocalizationBoundaryProbe {
    var selection = "Cancel"
    var feedback = 0
    var actions = 0
}

private struct LocalizationBoundaryContent: View {
    let probe: LocalizationBoundaryProbe

    var body: some View {
        VStack(spacing: 12) {
            MonitorSavedCameraSettings(cameras: [
                .init(id: "SIMULATED-camera", name: "Continue", detail: "SIMULATED", network: "Continue")
            ], emptyHelp: "")
            CameraPairingCheckRow(.init(
                title: "Bluetooth link", subtitle: "Continue", state: .complete, stateLabel: "OK"))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("localization.pairing.identity")
            MonitorSettingsValueText(value: "Continue")
                .accessibilityIdentifier("localization.raw.value")
            MonitorSegmentedControl(
                options: ["Continue", "Cancel"],
                selection: Binding(get: { probe.selection }, set: { probe.selection = $0 }),
                title: { $0 }, onSelectionFeedback: { probe.feedback += 1 })
            MonitorSettingsActionPill(title: "Continue", action: { probe.actions += 1 })
                .accessibilityIdentifier("localization.semantic.continue")
        }
        .padding(16)
        .background(MonitorTheme.background)
    }
}
#endif
