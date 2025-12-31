package database

import "postgres"
import "core:fmt"

main :: proc() {
    fmt.println("=== Database Connection Test ===\n")
    
    db, ok := connect(
        host = "localhost",
        port = 5432,
        dbname = "testing_db",
        user = "test_user",
        password = "EarlyBuilder",
    )
    
    if !ok {
        fmt.println("✗ Failed to connect")
        return
    }
    defer disconnect(&db)
    
    fmt.println("✓ Database connected successfully!")
    
    // Test query
    result, query_ok := query(&db, "SELECT version()")
    if !query_ok {
        fmt.println("✗ Query failed")
        return
    }
    defer postgres.PQclear(result)
    
    version := postgres.PQgetvalue(result, 0, 0)
    fmt.printfln("✓ PostgreSQL version: %s", version)
}