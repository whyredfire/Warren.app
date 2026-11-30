// Copyright (c) Tailscale Inc & contributors
// SPDX-License-Identifier: BSD-3-Clause

// Package resolver answers a tunnel's DNS queries: the names in its hosts
// table itself, and the others by forwarding them to the tunnel's DNS servers.
// It is a trimmed copy of Tailscale's net/dns/resolver.
package resolver

import (
	"context"
	"encoding/binary"
	"errors"
	"io"
	"net"
	"net/netip"
	"strings"
	"time"

	dns "golang.org/x/net/dns/dnsmessage"

	"wireguard-helper/internal/tailscale/logger"
)

const (
	headerBytes = 12
	// defaultTTL is short, so that a host changed or removed stops answering soon.
	defaultTTL = 10 * time.Second
	// queryTimeout bounds a forwarded query, like dig's default.
	queryTimeout = 5 * time.Second
	// tcpIdleTimeout closes a client's TCP connection that sends no more queries.
	tcpIdleTimeout = 10 * time.Second
)

// Resolver serves DNS on one address, over UDP and TCP.
type Resolver struct {
	logf      logger.Logf
	hosts     map[string][]netip.Addr // by lowercase name, with the trailing dot
	upstreams []netip.AddrPort
	udp       *net.UDPConn
	tcp       *net.TCPListener
}

// Listen starts a resolver on addr that answers for hosts, and forwards the
// other queries to upstreams. Without upstreams, those fail.
func Listen(logf logger.Logf, addr netip.AddrPort, hosts map[string][]netip.Addr, upstreams []netip.AddrPort) (*Resolver, error) {
	r := &Resolver{logf: logf, hosts: map[string][]netip.Addr{}, upstreams: upstreams}
	for name, addrs := range hosts {
		fqdn := strings.ToLower(strings.TrimSuffix(name, ".")) + "."
		r.hosts[fqdn] = append(r.hosts[fqdn], addrs...)
	}
	var err error
	if r.udp, err = net.ListenUDP("udp", net.UDPAddrFromAddrPort(addr)); err != nil {
		return nil, err
	}
	// The same port for TCP, which matters when addr's port is 0, as in tests.
	tcpAddr := net.TCPAddrFromAddrPort(netip.AddrPortFrom(addr.Addr(), r.Addr().Port()))
	if r.tcp, err = net.ListenTCP("tcp", tcpAddr); err != nil {
		r.udp.Close()
		return nil, err
	}
	go r.serveUDP()
	go r.serveTCP()
	return r, nil
}

// Addr returns the address the resolver serves on.
func (r *Resolver) Addr() netip.AddrPort {
	return r.udp.LocalAddr().(*net.UDPAddr).AddrPort()
}

func (r *Resolver) Close() error {
	return errors.Join(r.udp.Close(), r.tcp.Close())
}

func (r *Resolver) serveUDP() {
	buf := make([]byte, 65535)
	for {
		n, from, err := r.udp.ReadFromUDPAddrPort(buf)
		if err != nil {
			return // closed
		}
		query := append([]byte(nil), buf[:n]...)
		go func() {
			if resp := r.query(query, "udp"); resp != nil {
				r.udp.WriteToUDPAddrPort(resp, from)
			}
		}()
	}
}

func (r *Resolver) serveTCP() {
	for {
		conn, err := r.tcp.AcceptTCP()
		if err != nil {
			return // closed
		}
		go func() {
			defer conn.Close()
			for {
				conn.SetDeadline(time.Now().Add(tcpIdleTimeout))
				var length uint16
				if err := binary.Read(conn, binary.BigEndian, &length); err != nil {
					return
				}
				query := make([]byte, length)
				if _, err := io.ReadFull(conn, query); err != nil {
					return
				}
				resp := r.query(query, "tcp")
				if resp == nil {
					return
				}
				conn.SetDeadline(time.Now().Add(tcpIdleTimeout))
				if _, err := conn.Write(binary.BigEndian.AppendUint16(nil, uint16(len(resp)))); err != nil {
					return
				}
				if _, err := conn.Write(resp); err != nil {
					return
				}
			}
		}()
	}
}

// query returns the response to a query that came over family ("udp" or
// "tcp"), or nil for one too short to answer.
func (r *Resolver) query(query []byte, family string) []byte {
	if resp, ok := r.respondLocally(query); ok {
		return checkResponseSizeAndSetTC(resp, query, family)
	}
	ctx, cancel := context.WithTimeout(context.Background(), queryTimeout)
	defer cancel()
	resp, err := r.forward(ctx, query, family)
	if err != nil {
		resp, _ = errorResponse(query, dns.RCodeServerFailure)
		return resp
	}
	return checkResponseSizeAndSetTC(resp, query, family)
}

// respondLocally answers for the hosts, and for queries that can't be
// forwarded. It returns false for the others.
func (r *Resolver) respondLocally(query []byte) ([]byte, bool) {
	var parser dns.Parser
	header, err := parser.Start(query)
	if err != nil {
		return nil, true
	}
	if header.Response {
		return nil, true
	}
	question, err := parser.Question()
	if err != nil {
		resp, _ := marshalResponse(header, nil, dns.RCodeFormatError, nil)
		return resp, true
	}
	addrs, ok := r.hosts[strings.ToLower(question.Name.String())]
	if !ok {
		return nil, false
	}
	// The name exists, so a query of another type gets no records rather
	// than the upstream's, which would get around the hosts table.
	var answers []netip.Addr
	for _, addr := range addrs {
		switch {
		case question.Type == dns.TypeA && addr.Is4(),
			question.Type == dns.TypeAAAA && addr.Is6(),
			question.Type == dns.TypeALL:
			answers = append(answers, addr)
		}
	}
	resp, err := marshalResponse(header, &question, dns.RCodeSuccess, answers)
	if err != nil {
		r.logf("answering for %v: %v", question.Name, err)
		resp, _ = errorResponse(query, dns.RCodeServerFailure)
	}
	return resp, true
}

func marshalResponse(header dns.Header, question *dns.Question, rcode dns.RCode, addrs []netip.Addr) ([]byte, error) {
	header.Response = true
	header.Authoritative = true
	// Not DNSSEC-validated, whatever the query asked.
	header.AuthenticData = false
	header.RecursionAvailable = header.RecursionDesired
	header.RCode = rcode
	builder := dns.NewBuilder(nil, header)
	if len(addrs) > 1 {
		builder.EnableCompression()
	}
	if question != nil {
		if err := builder.StartQuestions(); err != nil {
			return nil, err
		}
		if err := builder.Question(*question); err != nil {
			return nil, err
		}
	}
	if rcode == dns.RCodeSuccess && question != nil {
		if err := builder.StartAnswers(); err != nil {
			return nil, err
		}
		for _, addr := range addrs {
			if err := marshalIP(question.Name, addr, &builder); err != nil {
				return nil, err
			}
		}
	}
	return builder.Finish()
}

func marshalIP(name dns.Name, addr netip.Addr, builder *dns.Builder) error {
	header := dns.ResourceHeader{Name: name, Class: dns.ClassINET, TTL: uint32(defaultTTL / time.Second)}
	if addr.Is4() {
		header.Type = dns.TypeA
		return builder.AResource(header, dns.AResource{A: addr.As4()})
	}
	header.Type = dns.TypeAAAA
	return builder.AAAAResource(header, dns.AAAAResource{AAAA: addr.As16()})
}

// errorResponse returns a response with rcode to query.
func errorResponse(query []byte, rcode dns.RCode) ([]byte, error) {
	var parser dns.Parser
	header, err := parser.Start(query)
	if err != nil {
		return nil, err
	}
	question, err := parser.Question()
	if err != nil {
		return marshalResponse(header, nil, rcode, nil)
	}
	return marshalResponse(header, &question, rcode, nil)
}
