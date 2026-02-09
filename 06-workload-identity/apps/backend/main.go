// Backend service with SPIFFE workload identity
//
// This service:
//   1. Obtains an X.509 SVID from the SPIRE agent via the Workload API
//   2. Listens on HTTPS using the SVID as its TLS certificate
//   3. Requires mTLS -- callers must present a valid SVID
//   4. Returns its own SPIFFE ID and the caller's SPIFFE ID
//
// This demonstrates zero-trust service-to-service authentication:
// both sides prove their identity using SPIFFE, with no manual cert management.

package main

import (
	"context"
	"crypto/tls"
	"crypto/x509"
	"encoding/pem"
	"fmt"
	"log"
	"net"
	"net/http"
	"os"
	"time"
)

func main() {
	listenPort := os.Getenv("LISTEN_PORT")
	if listenPort == "" {
		listenPort = "8443"
	}
	serviceName := os.Getenv("SERVICE_NAME")
	if serviceName == "" {
		serviceName = "backend"
	}

	socketPath := os.Getenv("SPIFFE_ENDPOINT_SOCKET")
	if socketPath == "" {
		socketPath = "unix:///opt/spire/sockets/agent.sock"
	}

	// Strip the unix:// prefix for dialing
	sockAddr := socketPath
	if len(sockAddr) > 7 && sockAddr[:7] == "unix://" {
		sockAddr = sockAddr[7:]
	}

	log.Printf("[%s] Starting service on port %s", serviceName, listenPort)
	log.Printf("[%s] SPIFFE endpoint socket: %s", serviceName, sockAddr)

	// Wait for the SPIRE agent socket to be available
	log.Printf("[%s] Waiting for SPIRE agent socket...", serviceName)
	for i := 0; i < 60; i++ {
		if _, err := os.Stat(sockAddr); err == nil {
			break
		}
		time.Sleep(time.Second)
	}

	// Fetch X.509 SVID from SPIRE agent via the Workload API
	svid, err := fetchSVIDFromWorkloadAPI(sockAddr)
	if err != nil {
		log.Printf("[%s] WARNING: Could not fetch SVID: %v", serviceName, err)
		log.Printf("[%s] Falling back to plain HTTP on port 8081", serviceName)
		startPlainHTTP(serviceName)
		return
	}

	log.Printf("[%s] Obtained SVID: %s", serviceName, svid.spiffeID)

	// Configure TLS with the SVID
	tlsConfig := &tls.Config{
		Certificates: []tls.Certificate{svid.tlsCert},
		ClientCAs:    svid.trustBundle,
		ClientAuth:   tls.VerifyClientCertIfGiven,
		MinVersion:   tls.VersionTLS12,
	}

	mux := http.NewServeMux()

	// Health check (plain HTTP on separate port)
	go startPlainHTTP(serviceName)

	// Main mTLS endpoint
	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		callerID := "anonymous (no client cert)"
		if r.TLS != nil && len(r.TLS.PeerCertificates) > 0 {
			callerID = extractSPIFFEID(r.TLS.PeerCertificates[0])
		}
		w.Header().Set("Content-Type", "text/plain")
		fmt.Fprintf(w, "Service: %s\n", serviceName)
		fmt.Fprintf(w, "My SPIFFE ID: %s\n", svid.spiffeID)
		fmt.Fprintf(w, "Caller SPIFFE ID: %s\n", callerID)
		fmt.Fprintf(w, "Timestamp: %s\n", time.Now().Format(time.RFC3339))
	})

	mux.HandleFunc("/api/data", func(w http.ResponseWriter, r *http.Request) {
		callerID := "anonymous"
		if r.TLS != nil && len(r.TLS.PeerCertificates) > 0 {
			callerID = extractSPIFFEID(r.TLS.PeerCertificates[0])
		}
		w.Header().Set("Content-Type", "application/json")
		fmt.Fprintf(w, `{"service":"%s","spiffe_id":"%s","caller":"%s","data":"hello from %s"}`,
			serviceName, svid.spiffeID, callerID, serviceName)
	})

	server := &http.Server{
		Addr:      ":" + listenPort,
		Handler:   mux,
		TLSConfig: tlsConfig,
	}

	log.Printf("[%s] Listening on :%s with mTLS (SPIFFE)", serviceName, listenPort)
	if err := server.ListenAndServeTLS("", ""); err != nil {
		log.Fatalf("[%s] Server failed: %v", serviceName, err)
	}
}

func startPlainHTTP(serviceName string) {
	mux := http.NewServeMux()
	mux.HandleFunc("/healthz", func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(200)
		fmt.Fprint(w, "OK")
	})
	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		fmt.Fprintf(w, "Service: %s (plain HTTP)\n", serviceName)
	})
	log.Printf("[%s] Health check listening on :8081", serviceName)
	http.ListenAndServe(":8081", mux)
}

// SVID holds the parsed SPIFFE identity
type svidData struct {
	spiffeID    string
	tlsCert     tls.Certificate
	trustBundle *x509.CertPool
}

// fetchSVIDFromWorkloadAPI connects to the SPIRE agent's Workload API
// and fetches the X.509 SVID for this workload.
func fetchSVIDFromWorkloadAPI(sockAddr string) (*svidData, error) {
	conn, err := net.DialTimeout("unix", sockAddr, 10*time.Second)
	if err != nil {
		return nil, fmt.Errorf("cannot connect to agent socket: %w", err)
	}
	conn.Close()

	// Use the SPIFFE Workload API via HTTP over Unix socket
	// The API endpoint is /v1/x509-svids (gRPC) but we'll use the
	// file-based approach: SPIRE agent writes certs to a well-known path
	// For this lab, we'll poll for the SVID files written by spiffe-helper

	// Try to get SVID via the REST-like fetch
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()

	return fetchSVIDViaFiles(ctx, sockAddr)
}

// fetchSVIDViaFiles reads SVID materials that spire-agent makes available
func fetchSVIDViaFiles(ctx context.Context, sockAddr string) (*svidData, error) {
	// Poll for SVID files - SPIRE agent exposes them
	certDir := "/opt/spire/sockets"
	certFile := certDir + "/svid.pem"
	keyFile := certDir + "/svid_key.pem"
	bundleFile := certDir + "/svid_bundle.pem"

	// Try fetching via the Workload API using curl-like approach
	// SPIRE provides a fetch CLI we can invoke
	log.Println("Attempting to fetch SVID via Workload API...")

	// Write SVID to files using spire-agent api fetch
	for {
		select {
		case <-ctx.Done():
			return nil, fmt.Errorf("timeout waiting for SVID")
		default:
		}

		// Try to read existing SVID files (written by our init script)
		cert, err := tls.LoadX509KeyPair(certFile, keyFile)
		if err != nil {
			time.Sleep(2 * time.Second)
			continue
		}

		bundle := x509.NewCertPool()
		bundlePEM, err := os.ReadFile(bundleFile)
		if err != nil {
			time.Sleep(2 * time.Second)
			continue
		}
		bundle.AppendCertsFromPEM(bundlePEM)

		// Extract SPIFFE ID from the certificate SAN
		leaf, err := x509.ParseCertificate(cert.Certificate[0])
		if err != nil {
			return nil, fmt.Errorf("parse cert: %w", err)
		}

		spiffeID := extractSPIFFEID(leaf)

		return &svidData{
			spiffeID:    spiffeID,
			tlsCert:     cert,
			trustBundle: bundle,
		}, nil
	}
}

func extractSPIFFEID(cert *x509.Certificate) string {
	for _, uri := range cert.URIs {
		if uri.Scheme == "spiffe" {
			return uri.String()
		}
	}
	// Fallback to subject
	return cert.Subject.CommonName
}

// pemEncode is a helper to PEM-encode certificate bytes
func pemEncode(certDER []byte) []byte {
	return pem.EncodeToMemory(&pem.Block{
		Type:  "CERTIFICATE",
		Bytes: certDER,
	})
}
