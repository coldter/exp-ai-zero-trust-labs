// Frontend service with SPIFFE workload identity
//
// This service:
//   1. Obtains an X.509 SVID from the SPIRE agent
//   2. Serves HTTP on a plain port for users
//   3. Calls the backend using mTLS with its SVID
//   4. Displays identity information from both services
//
// This shows the full chain: user -> frontend -> (mTLS/SPIFFE) -> backend

package main

import (
	"crypto/tls"
	"crypto/x509"
	"fmt"
	"io"
	"log"
	"net"
	"net/http"
	"os"
	"time"
)

func main() {
	listenPort := os.Getenv("LISTEN_PORT")
	if listenPort == "" {
		listenPort = "8080"
	}
	serviceName := os.Getenv("SERVICE_NAME")
	if serviceName == "" {
		serviceName = "frontend"
	}
	backendURL := os.Getenv("BACKEND_URL")
	if backendURL == "" {
		backendURL = "https://backend:8443"
	}

	socketPath := os.Getenv("SPIFFE_ENDPOINT_SOCKET")
	if socketPath == "" {
		socketPath = "unix:///opt/spire/sockets/agent.sock"
	}
	sockAddr := socketPath
	if len(sockAddr) > 7 && sockAddr[:7] == "unix://" {
		sockAddr = sockAddr[7:]
	}

	log.Printf("[%s] Starting service on port %s", serviceName, listenPort)

	// Wait for SPIRE agent socket
	for i := 0; i < 60; i++ {
		if _, err := os.Stat(sockAddr); err == nil {
			break
		}
		time.Sleep(time.Second)
	}

	// Load SVID for outbound mTLS to backend
	svidCert, trustPool, spiffeID := loadSVID(serviceName)

	mux := http.NewServeMux()

	mux.HandleFunc("/healthz", func(w http.ResponseWriter, r *http.Request) {
		w.WriteHeader(200)
		fmt.Fprint(w, "OK")
	})

	mux.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "text/plain")
		fmt.Fprintf(w, "=== Frontend Service ===\n")
		fmt.Fprintf(w, "Service: %s\n", serviceName)
		fmt.Fprintf(w, "My SPIFFE ID: %s\n", spiffeID)
		fmt.Fprintf(w, "Timestamp: %s\n\n", time.Now().Format(time.RFC3339))

		// Call backend with mTLS
		if svidCert != nil {
			backendResp, err := callBackend(backendURL, svidCert, trustPool)
			if err != nil {
				fmt.Fprintf(w, "=== Backend Call ===\n")
				fmt.Fprintf(w, "Error: %v\n", err)
			} else {
				fmt.Fprintf(w, "=== Backend Response ===\n")
				fmt.Fprintf(w, "%s\n", backendResp)
			}
		} else {
			fmt.Fprintf(w, "=== Backend Call ===\n")
			fmt.Fprintf(w, "No SVID available - cannot make mTLS call\n")
		}
	})

	log.Printf("[%s] Listening on :%s (plain HTTP for users)", serviceName, listenPort)
	if err := http.ListenAndServe(":"+listenPort, mux); err != nil {
		log.Fatalf("[%s] Server failed: %v", serviceName, err)
	}
}

func loadSVID(serviceName string) (*tls.Certificate, *x509.CertPool, string) {
	certDir := "/opt/spire/sockets"
	certFile := certDir + "/svid.pem"
	keyFile := certDir + "/svid_key.pem"
	bundleFile := certDir + "/svid_bundle.pem"

	// Wait for SVID files to be available
	for i := 0; i < 30; i++ {
		cert, err := tls.LoadX509KeyPair(certFile, keyFile)
		if err != nil {
			log.Printf("[%s] Waiting for SVID files... (%v)", serviceName, err)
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

		// Extract SPIFFE ID
		leaf, _ := x509.ParseCertificate(cert.Certificate[0])
		spiffeID := "unknown"
		if leaf != nil {
			for _, uri := range leaf.URIs {
				if uri.Scheme == "spiffe" {
					spiffeID = uri.String()
				}
			}
		}

		log.Printf("[%s] Loaded SVID: %s", serviceName, spiffeID)
		return &cert, bundle, spiffeID
	}

	log.Printf("[%s] WARNING: Could not load SVID, running without identity", serviceName)
	return nil, nil, "none (no SVID)"
}

func callBackend(backendURL string, cert *tls.Certificate, trustPool *x509.CertPool) (string, error) {
	transport := &http.Transport{
		TLSClientConfig: &tls.Config{
			Certificates: []tls.Certificate{*cert},
			RootCAs:      trustPool,
			MinVersion:   tls.VersionTLS12,
		},
		DialContext: (&net.Dialer{
			Timeout: 5 * time.Second,
		}).DialContext,
	}

	client := &http.Client{
		Transport: transport,
		Timeout:   10 * time.Second,
	}

	resp, err := client.Get(backendURL + "/api/data")
	if err != nil {
		return "", fmt.Errorf("backend call failed: %w", err)
	}
	defer resp.Body.Close()

	body, err := io.ReadAll(resp.Body)
	if err != nil {
		return "", fmt.Errorf("read response: %w", err)
	}

	return string(body), nil
}
