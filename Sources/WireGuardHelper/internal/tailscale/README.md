Copied from [tailscale](https://github.com/tailscale/tailscale) at b31eb1c, under the BSD 3-Clause license in LICENSE,
except `netmon/monitor.go`, `dns/cleanup.go` and the tests, which belong to this project.

`resolver` is trimmed from Tailscale's `net/dns/resolver` at af75ded: it answers for a tunnel's hosts and forwards
the other queries to the tunnel's DNS servers over UDP and TCP, without DNS over HTTPS, metrics or Tailscale's own names.
