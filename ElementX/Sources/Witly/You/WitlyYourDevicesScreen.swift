//
// Copyright 2026 Witly
// SPDX-License-Identifier: AGPL-3.0-only
//

import Compound
import SwiftUI

/// Your devices, over the view model of `WitlyDevicesScreen`.
struct WitlyYourDevicesScreen: View {
    @Bindable var context: WitlyDevicesViewModelType.Context
    let onOpenKnows: () -> Void
    
    var body: some View {
        WitlyPage(title: WitlySetting.devices.title) {
            if let notice = context.viewState.notice {
                WitlyBoardFoot(text: notice)
            }
            switch context.viewState.list {
            case .loading:
                ProgressView()
                    .frame(maxWidth: .infinity, minHeight: 120)
                    .accessibilityLabel(L10n.commonLoading)
            case .failed(let failure):
                WitlyBoardMessage(mascot: .off,
                                  title: failure == .offline ? UntranslatedL10n.screenWitlyDevicesOffline : UntranslatedL10n.screenWitlyDevicesLoadFailed,
                                  actionTitle: L10n.actionTryAgain) { context.send(viewAction: .load) }
            case .loaded(let devices):
                list(this: devices.filter(\.isThisDevice), others: devices.filter { !$0.isThisDevice })
            }
        }
        .refreshable { context.send(viewAction: .load) }
        .task { context.send(viewAction: .load) }
        .sheet(item: $context.pendingSignOut) { request in
            WitlySignOutQuestion(request: request, context: context)
        }
    }
    
    @ViewBuilder
    private func list(this: [WitlyDevice], others: [WitlyDevice]) -> some View {
        if !this.isEmpty {
            WitlyBoardGroup(title: UntranslatedL10n.screenWitlyDevicesThisDevice) {
                ForEach(this) { WitlyBoardRow(icon: $0.icon, title: $0.shownName, value: activity(of: $0)) }
            }
        }
        if others.isEmpty {
            WitlyBoardFoot(text: UntranslatedL10n.screenWitlyDevicesOnlyHere)
        } else {
            WitlyBoardGroup(title: UntranslatedL10n.screenWitlyDevicesOtherDevices) {
                ForEach(others) { device in
                    WitlyBoardRow(icon: device.icon, title: device.shownName, note: activity(of: device),
                                  value: UntranslatedL10n.screenWitlyDevicesSignOut, needsYou: true, leads: false) {
                        context.send(viewAction: .requestSignOut(.one(device)))
                    }
                }
                WitlyBoardRow(icon: .compound(\.leave), title: UntranslatedL10n.screenWitlyDevicesSignOutOthers, isDanger: true, leads: false) {
                    context.send(viewAction: .requestSignOut(.allOthers))
                }
                .accessibilityIdentifier(WitlyDevicesA11yIdentifiers.signOutOthers)
            }
        }
        WitlyBoardFoot(text: UntranslatedL10n.screenWitlyDevicesAiFoot)
        WitlyBoardGroup {
            WitlyBoardRow(icon: WitlySetting.knows.icon, title: WitlySetting.knows.title, value: UntranslatedL10n.screenWitlySettingsLocked, action: onOpenKnows)
        }
    }
    
    private func activity(of device: WitlyDevice) -> String {
        WitlyDeviceActivity.label(isThisDevice: device.isThisDevice, lastActiveAt: device.lastActiveAt)
    }
}

private extension WitlyDevice {
    var icon: WitlyBoardIcon {
        isTablet ? .system(.ipad) : WitlySetting.devices.icon
    }
    
    var shownName: String {
        name ?? UntranslatedL10n.screenWitlyDevicesUnnamed
    }
}

/// The question before a device is signed out, in the words of `WitlyDeviceSignOutScreen`.
struct WitlySignOutQuestion: View {
    let request: WitlyDeviceSignOut
    let context: WitlyDevicesViewModelType.Context
    
    @State private var height: CGFloat = 260
    
    var body: some View {
        ScrollView {
            VStack(spacing: WitlyTokens.Space.betweenGroups) {
                Text(title)
                    .font(WitlyTokens.Fonts.dialogTitle)
                    .foregroundStyle(WitlyTokens.ink)
                    .accessibilityAddTraits(.isHeader)
                Text(explanation)
                    .font(WitlyTokens.Fonts.body)
                    .foregroundStyle(WitlyTokens.muted)
                if let error = context.viewState.signOutError {
                    Text(error)
                        .font(WitlyTokens.Fonts.body)
                        .foregroundStyle(WitlyTokens.danger)
                }
                VStack(spacing: 4) {
                    WitlySteadyButton(role: .destructive) {
                        context.send(viewAction: .confirmSignOut)
                    } label: {
                        // The title keeps the height of the button.
                        Text(context.viewState.signOutError == nil ? UntranslatedL10n.screenWitlyDevicesSignOut : L10n.actionTryAgain)
                            .opacity(context.viewState.isSigningOut ? 0 : 1)
                            .accessibilityHidden(context.viewState.isSigningOut)
                            .overlay {
                                if context.viewState.isSigningOut {
                                    ProgressView()
                                        .accessibilityLabel(L10n.commonLoading)
                                }
                            }
                    }
                    .buttonStyle(WitlyMainButtonStyle(isDestructive: true))
                    .witlyWaitsUnderFirstTap()
                    .accessibilityIdentifier(WitlyDevicesA11yIdentifiers.confirm)
                    WitlyTextButton(title: L10n.actionCancel) { context.send(viewAction: .cancelSignOut) }
                }
                .disabled(context.viewState.isSigningOut)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 22)
            .padding(.top, 28)
            .padding(.bottom, 8)
            .witlySteadyButtons()
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
        }
        .witlyFadesWhereCut(height: 40)
        .background { WitlyTokens.paper.ignoresSafeArea() }
        .witlySheetHeight(height)
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(context.viewState.isSigningOut)
    }
    
    private var title: String {
        switch request {
        case .one(let device): UntranslatedL10n.screenWitlyDevicesConfirmTitle(device.shownName)
        case .allOthers: UntranslatedL10n.screenWitlyDevicesConfirmOthersTitle
        }
    }
    
    private var explanation: String {
        switch request {
        case .one: UntranslatedL10n.screenWitlyDevicesConfirmMessage
        case .allOthers: UntranslatedL10n.screenWitlyDevicesConfirmOthersMessage
        }
    }
}
