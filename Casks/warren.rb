cask "warren" do
  # The release workflow sets the version and checksum.
  version "2.0.0"
  sha256 "f3853b8f13f6425efcb0d92b6ebc05418ad22d43323231379ebc6b293f2e25a3"

  url "https://github.com/whyredfire/Warren.app/releases/download/v#{version}/Warren.zip"
  name "Warren"
  desc "WireGuard client for the menu bar"
  homepage "https://github.com/whyredfire/Warren.app"

  livecheck do
    url :url
    strategy :github_latest
  end

  auto_updates true
  depends_on arch: :arm64
  depends_on macos: :tahoe

  app "Warren.app"

  # Warren isn't notarized, so Gatekeeper would otherwise block its first launch
  postflight_steps do
    run "/usr/bin/xattr", args: ["-dr", "com.apple.quarantine", "{{appdir}}/Warren.app"]
  end

  uninstall launchctl: "dev.whyredfire.warren.helper",
            quit:      "dev.whyredfire.warren",
            delete:    [
              "/Library/LaunchDaemons/dev.whyredfire.warren.helper.plist",
              "/Library/PrivilegedHelperTools/dev.whyredfire.warren.helper",
            ]

  zap trash: [
    "~/Library/Application Support/dev.whyredfire.warren",
    "~/Library/Caches/dev.whyredfire.warren",
    "~/Library/HTTPStorages/dev.whyredfire.warren",
    "~/Library/HTTPStorages/dev.whyredfire.warren.binarycookies",
    "~/Library/Preferences/dev.whyredfire.warren.plist",
  ]
end
