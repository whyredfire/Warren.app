// Copyright (c) Tailscale Inc & contributors
// SPDX-License-Identifier: BSD-3-Clause

package resolver

import (
	"context"
	"encoding/binary"
	"errors"
	"fmt"
	"io"
	"net"
	"net/netip"
	"time"

	dns "golang.org/x/net/dns/dnsmessage"
)

const (
	// maxResponseBytes is the largest UDP response read from an upstream.
	maxResponseBytes = 4095
	// dnsFlagTruncated is set in the flags word when the packet is truncated.
	dnsFlagTruncated = 0x200
	// upstreamDelay is how long to wait for an upstream before also asking the next one.
	upstreamDelay = 200 * time.Millisecond
)

var errNoUpstreams = errors.New("no DNS servers to forward to")

// forward asks the upstreams, one more every upstreamDelay, and returns the
// first answer that isn't a failure. A query that came over TCP goes over TCP,
// as its answer may not fit in a datagram.
func (r *Resolver) forward(ctx context.Context, query []byte, family string) ([]byte, error) {
	if len(r.upstreams) == 0 {
		return nil, errNoUpstreams
	}
	if len(query) < headerBytes {
		return nil, io.ErrUnexpectedEOF
	}
	ctx, cancel := context.WithCancel(ctx)
	defer cancel()
	type result struct {
		resp []byte
		err  error
	}
	results := make(chan result, len(r.upstreams))
	for i, upstream := range r.upstreams {
		go func() {
			select {
			case <-time.After(time.Duration(i) * upstreamDelay):
			case <-ctx.Done():
				results <- result{err: ctx.Err()}
				return
			}
			send := sendUDP
			if family == "tcp" {
				send = sendTCP
			}
			resp, err := send(ctx, query, upstream)
			// An answer cut short over UDP is complete over TCP.
			if err == nil && family == "udp" && truncatedFlagSet(resp) {
				if tcpResp, tcpErr := sendTCP(ctx, query, upstream); tcpErr == nil {
					resp = tcpResp
				}
			}
			results <- result{resp, err}
		}()
	}
	var errs []error
	for range r.upstreams {
		res := <-results
		if res.err == nil {
			return res.resp, nil
		}
		errs = append(errs, res.err)
	}
	return nil, errors.Join(errs...)
}

// rcodeError is an upstream's failure answer, such as SERVFAIL, which another upstream may do better than.
type rcodeError dns.RCode

func (e rcodeError) Error() string { return fmt.Sprintf("upstream answered %v", dns.RCode(e)) }

func checkRCode(resp []byte) error {
	switch rcode := getRCode(resp); rcode {
	case dns.RCodeServerFailure, dns.RCodeRefused:
		return rcodeError(rcode)
	}
	return nil
}

func sendUDP(ctx context.Context, query []byte, upstream netip.AddrPort) ([]byte, error) {
	var dialer net.Dialer
	// Connected, so the kernel drops datagrams from any other address.
	conn, err := dialer.DialContext(ctx, "udp", upstream.String())
	if err != nil {
		return nil, err
	}
	defer conn.Close()
	if deadline, ok := ctx.Deadline(); ok {
		conn.SetDeadline(deadline)
	}
	stop := context.AfterFunc(ctx, func() { conn.SetDeadline(time.Now()) })
	defer stop()
	if _, err := conn.Write(query); err != nil {
		return nil, err
	}
	// The 1 extra byte is to detect packet truncation.
	out := make([]byte, maxResponseBytes+1)
	for {
		n, err := conn.Read(out)
		if err != nil {
			return nil, err
		}
		// A datagram that doesn't carry the query's ID isn't its answer.
		if n < headerBytes || getTxID(out[:n]) != getTxID(query) {
			continue
		}
		if n > maxResponseBytes {
			n = maxResponseBytes
			setTCFlag(out[:n])
		}
		return out[:n], checkRCode(out[:n])
	}
}

func sendTCP(ctx context.Context, query []byte, upstream netip.AddrPort) ([]byte, error) {
	var dialer net.Dialer
	conn, err := dialer.DialContext(ctx, "tcp", upstream.String())
	if err != nil {
		return nil, err
	}
	defer conn.Close()
	if deadline, ok := ctx.Deadline(); ok {
		conn.SetDeadline(deadline)
	}
	stop := context.AfterFunc(ctx, func() { conn.SetDeadline(time.Now()) })
	defer stop()
	if _, err := conn.Write(append(binary.BigEndian.AppendUint16(nil, uint16(len(query))), query...)); err != nil {
		return nil, err
	}
	var length uint16
	if err := binary.Read(conn, binary.BigEndian, &length); err != nil {
		return nil, err
	}
	out := make([]byte, length)
	if _, err := io.ReadFull(conn, out); err != nil {
		return nil, err
	}
	if len(out) < headerBytes || getTxID(out) != getTxID(query) {
		return nil, errors.New("upstream answered another query")
	}
	return out, checkRCode(out)
}

func getTxID(packet []byte) uint16 {
	return binary.BigEndian.Uint16(packet[0:2])
}

func getRCode(packet []byte) dns.RCode {
	return dns.RCode(packet[3] & 0x0F)
}

func truncatedFlagSet(packet []byte) bool {
	return len(packet) >= headerBytes && binary.BigEndian.Uint16(packet[2:4])&dnsFlagTruncated != 0
}

func setTCFlag(packet []byte) {
	binary.BigEndian.PutUint16(packet[2:4], binary.BigEndian.Uint16(packet[2:4])|dnsFlagTruncated)
}

// findOPTRecord finds and validates the EDNS OPT record at the end of a DNS packet.
// Returns the requested buffer size and a pointer to the OPT record bytes if valid,
// or (0, nil) if no valid OPT record is found.
// The OPT record must be at the very end of the packet with no option codes.
func findOPTRecord(packet []byte) (requestedSize uint16, opt []byte) {
	const optFixedBytes = 11 // size of an OPT record with no option codes
	const edns0Version = 0   // EDNS version number (currently only version 0 is defined)

	if len(packet) < headerBytes+optFixedBytes {
		return 0, nil
	}
	if binary.BigEndian.Uint16(packet[10:12]) == 0 {
		// OPT shows up in an AR, so there must be no OPT
		return 0, nil
	}
	// https://datatracker.ietf.org/doc/html/rfc6891#section-6.1.2
	opt = packet[len(packet)-optFixedBytes:]
	if opt[0] != 0 || dns.Type(binary.BigEndian.Uint16(opt[1:3])) != dns.TypeOPT {
		return 0, nil
	}
	requestedSize = binary.BigEndian.Uint16(opt[3:5])
	if opt[6] != edns0Version || binary.BigEndian.Uint16(opt[9:11]) != 0 {
		return 0, nil
	}
	return requestedSize, opt
}

// checkResponseSizeAndSetTC sets the TC flag on a UDP response bigger than
// the client can take: the EDNS buffer size of its request, or else 512 bytes
// (RFC 1035), so that it asks again over TCP.
func checkResponseSizeAndSetTC(response []byte, request []byte, family string) []byte {
	if family != "udp" || len(response) < headerBytes || truncatedFlagSet(response) {
		return response
	}
	maxSize := 512
	if size, opt := findOPTRecord(request); opt != nil {
		maxSize = max(int(size), maxSize)
	}
	if len(response) > maxSize {
		setTCFlag(response)
	}
	return response
}
