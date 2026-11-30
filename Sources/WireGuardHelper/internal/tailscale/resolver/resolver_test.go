// SPDX-License-Identifier: MIT
// Copyright © 2018-2023 WireGuard LLC. All Rights Reserved.

package resolver

import (
	"encoding/binary"
	"io"
	"net"
	"net/netip"
	"slices"
	"testing"

	dns "golang.org/x/net/dns/dnsmessage"
)

var loopback = netip.MustParseAddrPort("127.0.0.1:0")

func listen(t *testing.T, hosts map[string][]netip.Addr, upstreams ...netip.AddrPort) *Resolver {
	r, err := Listen(t.Logf, loopback, hosts, upstreams)
	if err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() { r.Close() })
	return r
}

func makeQuery(t *testing.T, name string, typ dns.Type) []byte {
	b := dns.NewBuilder(nil, dns.Header{ID: 4242, RecursionDesired: true})
	b.StartQuestions()
	if err := b.Question(dns.Question{Name: dns.MustNewName(name), Type: typ, Class: dns.ClassINET}); err != nil {
		t.Fatal(err)
	}
	query, err := b.Finish()
	if err != nil {
		t.Fatal(err)
	}
	return query
}

type answer struct {
	rcode     dns.RCode
	addrs     []netip.Addr
	truncated bool
}

func parse(t *testing.T, resp []byte) answer {
	var msg dns.Message
	if err := msg.Unpack(resp); err != nil {
		t.Fatal(err)
	}
	if msg.ID != 4242 {
		t.Fatalf("answer to query %d", msg.ID)
	}
	a := answer{rcode: msg.RCode, truncated: msg.Truncated}
	for _, rr := range msg.Answers {
		switch body := rr.Body.(type) {
		case *dns.AResource:
			a.addrs = append(a.addrs, netip.AddrFrom4(body.A))
		case *dns.AAAAResource:
			a.addrs = append(a.addrs, netip.AddrFrom16(body.AAAA))
		}
	}
	return a
}

func askUDP(t *testing.T, r *Resolver, query []byte) answer {
	conn, err := net.Dial("udp", r.Addr().String())
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close()
	conn.Write(query)
	buf := make([]byte, 4096)
	n, err := conn.Read(buf)
	if err != nil {
		t.Fatal(err)
	}
	return parse(t, buf[:n])
}

func askTCP(t *testing.T, r *Resolver, query []byte) answer {
	conn, err := net.Dial("tcp", r.Addr().String())
	if err != nil {
		t.Fatal(err)
	}
	defer conn.Close()
	conn.Write(append(binary.BigEndian.AppendUint16(nil, uint16(len(query))), query...))
	var length uint16
	if err := binary.Read(conn, binary.BigEndian, &length); err != nil {
		t.Fatal(err)
	}
	resp := make([]byte, length)
	if _, err := io.ReadFull(conn, resp); err != nil {
		t.Fatal(err)
	}
	return parse(t, resp)
}

// upstream is a resolver that knows one name, standing in for a tunnel's DNS server.
func upstream(t *testing.T) netip.AddrPort {
	return listen(t, map[string][]netip.Addr{"upstream.example": {netip.MustParseAddr("192.0.2.1")}}).Addr()
}

func TestHosts(t *testing.T) {
	nas, nas6 := netip.MustParseAddr("10.0.0.5"), netip.MustParseAddr("fd00::5")
	r := listen(t, map[string][]netip.Addr{"NAS.home.": {nas, nas6}, "v4only.home": {nas}}, upstream(t))
	tests := []struct {
		name string
		typ  dns.Type
		want answer
	}{
		{"nas.home.", dns.TypeA, answer{rcode: dns.RCodeSuccess, addrs: []netip.Addr{nas}}},
		{"Nas.Home.", dns.TypeAAAA, answer{rcode: dns.RCodeSuccess, addrs: []netip.Addr{nas6}}},
		// The name exists, so no other type comes from the upstream.
		{"v4only.home.", dns.TypeAAAA, answer{rcode: dns.RCodeSuccess, addrs: nil}},
		{"nas.home.", dns.TypeHTTPS, answer{rcode: dns.RCodeSuccess, addrs: nil}},
		{"upstream.example.", dns.TypeA, answer{rcode: dns.RCodeSuccess, addrs: []netip.Addr{netip.MustParseAddr("192.0.2.1")}}},
	}
	for _, tt := range tests {
		for _, ask := range []func(*testing.T, *Resolver, []byte) answer{askUDP, askTCP} {
			if got := ask(t, r, makeQuery(t, tt.name, tt.typ)); got.rcode != tt.want.rcode || !slices.Equal(got.addrs, tt.want.addrs) {
				t.Errorf("%s %v: got %v, want %v", tt.name, tt.typ, got, tt.want)
			}
		}
	}
}

func TestForwardingFailsOver(t *testing.T) {
	// Nothing answers on the first upstream's port once it's closed.
	dead := listen(t, nil)
	deadAddr := dead.Addr()
	dead.Close()
	r := listen(t, nil, deadAddr, upstream(t))
	if got := askUDP(t, r, makeQuery(t, "upstream.example.", dns.TypeA)); len(got.addrs) != 1 {
		t.Errorf("got %v, want the second upstream's answer", got)
	}
}

func TestForwardingWithoutUpstreamsFails(t *testing.T) {
	r := listen(t, map[string][]netip.Addr{"nas.home": {netip.MustParseAddr("10.0.0.5")}})
	if got := askUDP(t, r, makeQuery(t, "sub.nas.home.", dns.TypeA)); got.rcode != dns.RCodeServerFailure {
		t.Errorf("got %v, want SERVFAIL", got)
	}
}

func TestBigAnswers(t *testing.T) {
	var addrs []netip.Addr
	for i := range 40 {
		addrs = append(addrs, netip.AddrFrom4([4]byte{10, 0, 1, byte(i)}))
	}
	// Its UDP answer is cut, so the forwarder asks it again over TCP.
	big := listen(t, map[string][]netip.Addr{"big.example": addrs})
	r := listen(t, nil, big.Addr())
	query := makeQuery(t, "big.example.", dns.TypeA)
	// Over 512 bytes, which a UDP query without EDNS can't take, so the client asks again over TCP.
	if got := askUDP(t, r, query); !got.truncated {
		t.Errorf("UDP: got %d addresses and no TC flag, want the TC flag", len(got.addrs))
	}
	if got := askTCP(t, r, query); got.truncated || len(got.addrs) != len(addrs) {
		t.Errorf("TCP: got %d addresses, truncated %v, want all %d", len(got.addrs), got.truncated, len(addrs))
	}
}
