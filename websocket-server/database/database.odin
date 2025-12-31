package database

import "postgres"
import "core:fmt"
import "core:strings"

DB_Connection :: struct {
    conn: ^postgres.PGconn,
}

// Connect to database
connect :: proc(host: string, port: int, dbname: string, user: string, password: string) -> (db: DB_Connection, ok: bool) {
    
    // Build connection string
    conninfo := fmt.tprintf(
        "host=%s port=%d dbname=%s user=%s password=%s",
        host, port, dbname, user, password,
    )
    
    conn := postgres.PQconnectdb(strings.clone_to_cstring(conninfo))
    
    if postgres.PQstatus(conn) != .CONNECTION_OK {
        error_msg := postgres.PQerrorMessage(conn)
        fmt.eprintfln("Database connection failed: %s", error_msg)
        postgres.PQfinish(conn)
        return {}, false
    }
    
    fmt.println("✓ Connected to PostgreSQL")
    
    return DB_Connection{conn = conn}, true
}

// Close connection
disconnect :: proc(db: ^DB_Connection) {
    if db.conn != nil {
        postgres.PQfinish(db.conn)
        db.conn = nil
    }
}

// Execute query (no results expected)
exec :: proc(db: ^DB_Connection, query: string) -> bool {
    
    result := postgres.PQexec(db.conn, strings.clone_to_cstring(query, context.temp_allocator))
    defer postgres.PQclear(result)
    
    status := postgres.PQresultStatus(result)
    
    if status != .PGRES_COMMAND_OK && status != .PGRES_TUPLES_OK {
        error_msg := postgres.PQresultErrorMessage(result)
        fmt.eprintfln("Query failed: %s", error_msg)
        return false
    }
    
    return true
}

// Query with results
query :: proc(db: ^DB_Connection, sql: string) -> (result: ^postgres.PGresult, ok: bool) {
    
    result = postgres.PQexec(db.conn, strings.clone_to_cstring(sql, context.temp_allocator))
    
    status := postgres.PQresultStatus(result)
    
    if status != .PGRES_TUPLES_OK {
        error_msg := postgres.PQresultErrorMessage(result)
        fmt.eprintfln("Query failed: %s", error_msg)
        postgres.PQclear(result)
        return nil, false
    }
    
    return result, true
}