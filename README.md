# Warren

A [WireGuard](https://www.wireguard.com/) client for macOS, based on the official WireGuard app.

Tunnels run in a helper that the app installs as a LaunchDaemon on first launch, after asking for an
administrator password. It creates the tunnel interfaces, runs wireguard-go on them and sets up their
routes and DNS, using network code from [Tailscale](https://github.com/tailscale/tailscale). Tunnels
stop when the app quits.

Several tunnels can be active at once. The tunnel list is their priority: a tunnel gets all the traffic
its AllowedIPs cover, except for what a tunnel higher in the list covers, however specific the lower
tunnel's AllowedIPs are. So a tunnel with `0.0.0.0/0` at the top takes all the traffic, and the next
tunnels take over their IPs when it stops. Its DNS servers come first too, and where tunnels' split DNS
has a domain in common, the higher tunnel answers for it. New tunnels go to the bottom
of the list; use the arrows below it to reorder.

## Install

Requires an Apple silicon Mac with macOS 26 or later.

With [Homebrew](https://brew.sh):

```sh
brew tap whyredfire/warren https://github.com/whyredfire/Warren.app
brew install --cask whyredfire/warren/warren
```

Or by hand:

1. Download [`Warren.zip`](https://github.com/whyredfire/Warren.app/releases/latest/download/Warren.zip),
   unzip it and move Warren to `/Applications`.
2. Warren isn't notarized, so macOS blocks the first launch. Choose **Open Anyway** in
   System Settings › Privacy & Security, or run:
   ```sh
   xattr -dr com.apple.quarantine /Applications/Warren.app
   ```
3. Open Warren. On first launch it installs its helper and asks for your administrator password.

Warren updates itself with [Sparkle](https://sparkle-project.org).

To uninstall, run `brew uninstall --cask warren` if you used Homebrew. Otherwise run
`sudo /Applications/Warren.app/Contents/Resources/helper-tool.sh uninstall`, then delete Warren.

## Building

The app builds with SwiftPM and the Xcode Command Line Tools, plus Go for the helper:

```
$ brew install go
$ scripts/build.sh
```

This produces an ad-hoc signed `build/Warren.app`. Set `SIGN_IDENTITY` to sign it with a
certificate instead.

## License

MIT, see [LICENSE](LICENSE).
