//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

enum WitlyDevicesA11yIdentifiers {
    static let settingsRow = "witly-settings-devices"
    static let signOutOthers = "witly-devices-sign_out_others"
    static let confirm = "witly-devices-confirm"
}

struct WitlyDevicesScreen: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Bindable var context: WitlyDevicesViewModelType.Context
    
    var body: some View {
        Form {
            introSection
            
            switch context.viewState.list {
            case .loading:
                Section {
                    ProgressView()
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .accessibilityLabel(L10n.commonLoading)
                }
            case .failed(let failure):
                failureSection(failure)
            case .loaded(let devices):
                deviceSections(devices)
            }
        }
        .compoundList()
        .navigationTitle(UntranslatedL10n.screenWitlyDevicesTitle)
        .navigationBarTitleDisplayMode(dynamicTypeSize.isAccessibilitySize ? .inline : .large)
        .refreshable { context.send(viewAction: .load) }
        .witlyKeepsDevicesFresh(context)
        .sheet(item: $context.pendingSignOut) {
            context.send(viewAction: .signOutPageClosed)
        } content: { request in
            WitlyDeviceSignOutScreen(request: request, context: context)
        }
        .witlyAsksToSignInAgain(context)
    }
    
    private var introSection: some View {
        Section {
            if context.viewState.asksWhatIsUnknown {
                message(UntranslatedL10n.screenWitlyDevicesUnrecognised)
            }
            if let notice = context.viewState.notice {
                message(notice)
            }
        } header: {
            Text(UntranslatedL10n.screenWitlyDevicesIntro)
                .font(.compound.bodyLG)
                .foregroundColor(.compound.textSecondary)
                .textCase(nil)
                .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 8, trailing: 4))
        }
    }
    
    private func failureSection(_ failure: WitlyDevicesFailure) -> some View {
        Section {
            message(failure == .offline ? UntranslatedL10n.screenWitlyDevicesOffline : UntranslatedL10n.screenWitlyDevicesLoadFailed)
            ListRow(label: .action(title: L10n.actionTryAgain, icon: \.restart),
                    kind: .button { context.send(viewAction: .load) })
        }
    }
    
    @ViewBuilder
    private func deviceSections(_ devices: [WitlyDevice]) -> some View {
        let this = devices.filter(\.isThisDevice)
        let others = devices.filter { !$0.isThisDevice }
        
        if !this.isEmpty {
            Section {
                ForEach(this) { deviceRow($0) }
            } header: {
                sectionHeader(UntranslatedL10n.screenWitlyDevicesThisDevice)
            }
        }
        
        if let text = context.viewState.textAboveOthers() {
            Section { message(text) }
        }
        
        Section {
            if others.isEmpty {
                message(UntranslatedL10n.screenWitlyDevicesOnlyThis)
            } else {
                ForEach(others) { deviceRow($0) }
            }
        } header: {
            sectionHeader(UntranslatedL10n.screenWitlyDevicesOtherDevices)
        } footer: {
            if others.isEmpty {
                aiFooter
            }
        }
        
        if !others.isEmpty {
            Section {
                ListRow(kind: .custom {
                    Button(role: .destructive) {
                        context.send(viewAction: .requestSignOut(.allOthers))
                    } label: {
                        Text(UntranslatedL10n.screenWitlyDevicesSignOutOthers)
                            .font(.compound.bodyLG)
                            .foregroundColor(.compound.textCriticalPrimary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .padding(.horizontal, ListRowPadding.horizontal)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier(WitlyDevicesA11yIdentifiers.signOutOthers)
                })
            } footer: {
                aiFooter
            }
        }
    }
    
    private func deviceRow(_ device: WitlyDevice) -> some View {
        let notConfirmed = context.viewState.notConfirmedText(for: device)
        let activity = context.viewState.activity(of: device)
        return ListRow(kind: .custom {
            WitlyAppRowLayout {
                CompoundIcon(\.mobile, size: .medium, relativeTo: .compound.bodyLG)
                    .foregroundColor(.compound.iconAccentPrimary)
                    .accessibilityHidden(true)
            } content: {
                VStack(alignment: .leading, spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(device.shownName)
                            .font(.compound.bodyLGSemibold)
                            .foregroundColor(.compound.textPrimary)
                        if let notConfirmed {
                            Text(UntranslatedL10n.screenWitlyDevicesNotConfirmed)
                                .font(.compound.bodyMDSemibold)
                                .foregroundColor(.compound.textSecondary)
                            Text(notConfirmed)
                                .font(.compound.bodyMD)
                                .foregroundColor(.compound.textSecondary)
                        }
                        Text(activity)
                            .font(.compound.bodyMD)
                            .foregroundColor(.compound.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(device.spokenText(notConfirmed: notConfirmed, activity: activity))
                    // Beside the button the text under the mark would be a narrow column.
                    if notConfirmed != nil {
                        signOutButton(device)
                    }
                }
            } trailing: {
                if !device.isThisDevice, notConfirmed == nil {
                    signOutButton(device)
                }
            }
            .padding(.horizontal, ListRowPadding.horizontal)
            .padding(.vertical, 14)
        })
    }
    
    private func signOutButton(_ device: WitlyDevice) -> some View {
        Button(UntranslatedL10n.screenWitlyDevicesSignOut) {
            context.send(viewAction: .requestSignOut(.one(device)))
        }
        .buttonStyle(WitlyPillButtonStyle())
        .accessibilityLabel(device.signOutLabel)
    }
    
    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .compoundListSectionHeader()
    }
    
    private var aiFooter: some View {
        Text(UntranslatedL10n.screenWitlyDevicesAiFooter)
            .compoundListSectionFooter()
    }
    
    private func message(_ text: String) -> some View {
        ListRow(kind: .custom {
            Text(text)
                .font(.compound.bodyMD)
                .foregroundColor(.compound.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, ListRowPadding.horizontal)
                .padding(.vertical, 14)
        })
    }
}

/// What both looks of the page share.
extension WitlyDevice {
    var shownName: String {
        name ?? UntranslatedL10n.screenWitlyDevicesUnnamed
    }
    
    var activity: String {
        WitlyDeviceActivity.label(isThisDevice: isThisDevice, lastActiveAt: lastActiveAt)
    }
    
    var signOutLabel: String {
        "\(UntranslatedL10n.screenWitlyDevicesSignOut) \(shownName)"
    }
    
    /// For VoiceOver: the name, the mark, and what it means.
    func spokenText(notConfirmed: String?, activity: String) -> String {
        guard let notConfirmed else { return "\(shownName), \(activity)" }
        return "\(shownName), \(UntranslatedL10n.screenWitlyDevicesNotConfirmed). \(notConfirmed) \(activity)"
    }
}

extension View {
    /// Loads the devices, and looks again while the page is open: a new phone shows within a minute, and its mark goes once it is
    /// confirmed.
    func witlyKeepsDevicesFresh(_ context: WitlyDevicesViewModelType.Context) -> some View {
        task {
            context.send(viewAction: .load)
            while await (try? Task.sleep(for: .seconds(20))) != nil {
                context.send(viewAction: .refresh)
            }
        }
    }
}

extension WitlyQuestion {
    /// "Sign in again first". Only "Log out here" does something.
    static func signInAgain(toSignOut request: WitlyDeviceSignOut, isPhone: Bool = UIDevice.current.isPhone, logOut: @escaping () -> Void) -> Self {
        let message = switch request {
        case .one(let device):
            if isPhone {
                UntranslatedL10n.screenWitlyDevicesSignInAgainMessageIphone(device.name ?? UntranslatedL10n.screenWitlyDevicesThatDevice)
            } else {
                UntranslatedL10n.screenWitlyDevicesSignInAgainMessageIpad(device.name ?? UntranslatedL10n.screenWitlyDevicesThatDevice)
            }
        case .allOthers:
            isPhone ? UntranslatedL10n.screenWitlyDevicesSignInAgainOthersIphone : UntranslatedL10n.screenWitlyDevicesSignInAgainOthersIpad
        }
        return .init(id: request.id, title: UntranslatedL10n.screenWitlyDevicesSignInAgainTitle, message: message,
                     answers: [.init(title: UntranslatedL10n.screenWitlyDevicesLogOutHere, isDanger: true, action: logOut)],
                     wayOut: .init(title: L10n.actionNotNow), startsAtTitle: true)
    }
}

extension View {
    /// Before this phone is logged out because the server asks for a new sign-in.
    func witlyAsksToSignInAgain(_ context: WitlyDevicesViewModelType.Context) -> some View {
        witlyQuestion(.init {
            context.signInRequiredFor.map { request in
                .signInAgain(toSignOut: request) { context.send(viewAction: .logOutHere) }
            }
        } set: { question in
            if question == nil {
                context.signInRequiredFor = nil
            }
        }, holding: context.witlyHold)
    }
}

extension View {
    /// For the title of the question. VoiceOver reads the line below with it.
    func witlySignOutFacts(_ facts: [String]) -> some View {
        accessibilityAddTraits(.isHeader)
            .accessibilityValue(facts.joined(separator: ", "))
    }
}

/// The one step between "Sign out" and signing a device out.
struct WitlyDeviceSignOutScreen: View {
    let request: WitlyDeviceSignOut
    let context: WitlyDevicesViewModelType.Context
    
    var body: some View {
        FullscreenDialog {
            VStack(spacing: 16) {
                BigIcon(icon: \.mobile)
                Text(title)
                    .font(.compound.headingMDBold)
                    .foregroundColor(.compound.textPrimary)
                    .multilineTextAlignment(.center)
                    .witlySignOutFacts(facts)
                if !facts.isEmpty {
                    Text(WitlyBoardModel.joined(facts))
                        .font(.compound.bodyMDSemibold)
                        .foregroundColor(.compound.textPrimary)
                        .multilineTextAlignment(.center)
                        .accessibilityHidden(true)
                }
                Text(explanation)
                    .font(.compound.bodyMD)
                    .foregroundColor(.compound.textSecondary)
                    .multilineTextAlignment(.center)
                if let error = context.viewState.signOutError {
                    Text(error)
                        .font(.compound.bodyMD)
                        .foregroundColor(.compound.textCriticalPrimary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 16)
        } bottomContent: {
            VStack(spacing: 16) {
                WitlySteadyButton(role: .destructive) {
                    context.send(viewAction: .confirmSignOut)
                } label: {
                    if context.viewState.isSigningOut {
                        ProgressView()
                            .accessibilityLabel(L10n.commonLoading)
                    } else {
                        Text(context.viewState.signOutError == nil ? UntranslatedL10n.screenWitlyDevicesSignOut : L10n.actionTryAgain)
                    }
                }
                .buttonStyle(.compound(.primary))
                .witlyWaitsUnderFirstTap()
                .accessibilityIdentifier(WitlyDevicesA11yIdentifiers.confirm)
                
                WitlySteadyButton(L10n.actionCancel) { context.send(viewAction: .cancelSignOut) }
                    .buttonStyle(.compound(.tertiary))
            }
            .disabled(context.viewState.isSigningOut)
        }
        .background()
        .backgroundStyle(.compound.bgCanvasDefault)
        .interactiveDismissDisabled(context.viewState.isSigningOut)
    }
    
    private var facts: [String] {
        context.viewState.signOutFacts(for: request)
    }
    
    private var title: String {
        switch request {
        case .one(let device):
            UntranslatedL10n.screenWitlyDevicesConfirmTitle(device.shownName)
        case .allOthers:
            UntranslatedL10n.screenWitlyDevicesConfirmOthersTitle
        }
    }
    
    private var explanation: String {
        switch request {
        case .one: UntranslatedL10n.screenWitlyDevicesConfirmMessage
        case .allOthers: UntranslatedL10n.screenWitlyDevicesConfirmOthersMessage
        }
    }
}

// MARK: - Previews

private nonisolated struct PreviewDevicesService: WitlyDevicesService {
    let list: [WitlyDevice]
    
    func devices() async throws -> [WitlyDevice] {
        list
    }
    
    func signOut(deviceID: String) async throws { }
    func signOutOtherDevices() async throws { }
}

struct WitlyDevicesScreen_Previews: PreviewProvider, TestablePreview {
    static let devices = [WitlyDevice(id: "inst1", name: "iPhone 17", lastActiveAt: nil, isThisDevice: true),
                          WitlyDevice(id: "inst2", name: "iPhone 13", lastActiveAt: Date(timeIntervalSince1970: 1_772_461_920), isThisDevice: false)]
    static let listViewModel = makeViewModel(devices)
    static let onlyThisViewModel = makeViewModel([devices[0]])
    
    static var previews: some View {
        ElementNavigationStack {
            WitlyDevicesScreen(context: listViewModel.context)
        }
        .previewDisplayName("Your devices")
        
        ElementNavigationStack {
            WitlyDevicesScreen(context: onlyThisViewModel.context)
        }
        .previewDisplayName("Only this phone")
        
        WitlyDeviceSignOutScreen(request: .one(devices[1]), context: listViewModel.context)
            .previewDisplayName("Confirm")
    }
    
    static func makeViewModel(_ list: [WitlyDevice]) -> WitlyDevicesViewModel {
        WitlyDevicesViewModel(ownDeviceID: "inst1", service: PreviewDevicesService(list: list), initialState: .init(list: .loaded(list)))
    }
}
