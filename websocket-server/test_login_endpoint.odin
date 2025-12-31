package main

// import "core:fmt"
// import "core:net"
// import "openssl"
// import "database"

// main :: proc() {
//     fmt.println("=== Login Endpoint Test ===\n")
    
//     // Connect to database
//     db, db_ok := database.connect(
//         host = "localhost",
//         port = 5432,
//         dbname = "testing_db",
//         user = "test_user",
//         password = "EarlyBuilder",
//     )
//     if !db_ok {
//         fmt.eprintln("Failed to connect to database")
//         return
//     }
//     defer database.disconnect(&db)
    
//     // Start simple HTTPS server
//     ssl_ctx := create_ssl_context()
//     if ssl_ctx == nil {
//         fmt.eprintln("Failed to create SSL context")
//         return
//     }
    
//     endpoint := net.Endpoint{
//         address = net.IP4_Loopback,
//         port = 8001,
//     }
    
//     listener, err := net.listen_tcp(endpoint)
//     if err != nil {
//         fmt.eprintln("Failed to listen:", err)
//         return
//     }
    
//     fmt.printfln("✓ Auth server listening on https://localhost:%d", endpoint.port)
//     fmt.println("✓ Try: curl -k -X POST https://localhost:8001/login -d '{\"username\":\"alice\",\"password\":\"alice_password_123\"}'")
//     fmt.println()
    
//     // Accept one connection
//     socket, addr, accept_err := net.accept_tcp(listener)
//     if accept_err != nil {
//         return
//     }
    
//     fmt.printfln("Connection from: %v", addr)
    
//     // TLS handshake
//     ssl := openssl.SSL_new(ssl_ctx)
//     openssl.SSL_set_fd(ssl, i32(socket))
    
//     if openssl.SSL_accept(ssl) <= 0 {
//         fmt.println("TLS handshake failed")
//         return
//     }
    
//     fmt.println("✓ TLS handshake successful")
    
//     // Handle request
//     handle_https_client(socket, ssl, &db)
// }