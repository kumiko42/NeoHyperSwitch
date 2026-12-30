import AppKit

/// Pages of this project. They open in the browser: the app itself never goes
/// online, so it cannot tell whether there is a newer version either.
enum ProjectPage: String {
    case home = ""
    case issues = "/issues"
    case latestRelease = "/releases/latest"

    func open() {
        guard let url = URL(string: "https://github.com/kumiko42/spk-mac-neohyperswitch" + rawValue) else { return }
        NSWorkspace.shared.open(url)
    }
}
