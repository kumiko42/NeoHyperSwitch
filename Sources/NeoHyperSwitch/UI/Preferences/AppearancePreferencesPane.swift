import AppKit

@MainActor
final class AppearancePreferencesPane: PreferencesContentController {
    override func loadView() {
        super.loadView()
        let slider = NSSlider(value: settings.thumbnailSize, minValue: 120, maxValue: 240, target: nil, action: nil)
        slider.isContinuous = true
        slider.widthAnchor.constraint(equalToConstant: 215).isActive = true
        slider.setAccessibilityLabel(tr("Thumbnail size"))
        let value = NSTextField(labelWithString: "")
        value.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        value.textColor = .secondaryLabelColor
        value.widthAnchor.constraint(equalToConstant: 48).isActive = true
        bind(slider) { [weak slider] in
            guard let slider else { return }
            AppSettings.shared.thumbnailSize = slider.doubleValue.rounded()
        }
        onReload { [weak slider, weak value] in
            slider?.doubleValue = AppSettings.shared.thumbnailSize
            value?.stringValue = "\(Int(AppSettings.shared.thumbnailSize)) pt"
        }
        let quality = popup(ThumbnailQuality.allCases.map(\.title),
                            read: { AppSettings.shared.thumbnailQuality.rawValue },
                            write: { AppSettings.shared.thumbnailQuality = ThumbnailQuality(rawValue: $0) ?? .medium })
        let theme = popup(AppearanceTheme.allCases.map(\.title),
                          read: { AppSettings.shared.appearanceTheme.rawValue },
                          write: { AppSettings.shared.appearanceTheme = AppearanceTheme(rawValue: $0) ?? .system })
        let badge = popup(AppIconBadge.allCases.map(\.title),
                          read: { AppSettings.shared.appIconBadge.rawValue },
                          write: { AppSettings.shared.appIconBadge = AppIconBadge(rawValue: $0) ?? .medium })
        let animation = popup(HideAnimation.allCases.map(\.title),
                              read: { AppSettings.shared.hideAnimation.rawValue },
                              write: { AppSettings.shared.hideAnimation = HideAnimation(rawValue: $0) ?? .none })
        install([
            section(tr("Window previews"), views: [grid([
                (tr("Thumbnail size:"), horizontal([slider, value])), (tr("Quality:"), quality),
                (tr("App icon on previews:"), badge)
            ]),
                checkbox(tr("Show large app icons while previews load"), key: \.showLargeAppIcons)]),
            separator(),
            section(tr("Switcher appearance"), views: [grid([(tr("Theme:"), theme), (tr("Hide animation:"), animation)])])
        ])
    }
}
