cask "warren" do
  # The release workflow sets the version and checksum.
  version "2.1.0"
  sha256 "1d6cada49884ab9df7d161e33c3c339f75275ebc9bb8d2c851a75cb0506f032f"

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
